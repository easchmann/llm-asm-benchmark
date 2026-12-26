/*
 * x86-64 assembly implementation of GEMM (General Matrix Multiply)
 * 
 * void gemm(long ni, long nj, long nk, double alpha, double beta, 
 *           double *C, const double *A, const double *B)
 *
 * Computes: C = beta * C + alpha * (A * B)
 * where A is ni x nk, B is nk x nj, C is ni x nj (all row-major)
 *
 * Strategy: For each row i of A (and C), for each 8-column block of C,
 * accumulate dot products over k, then update C.
 * Tail handling for remaining columns (nj % 8 != 0) is done scalar.
 */

.text
.globl gemm
.p2align 4

gemm:
    # Save callee-saved general-purpose registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save YMM8-YMM15 (callee-saved when using AVX)
    # Each YMM is 32 bytes, 8 registers = 256 bytes
    subq    $256, %rsp
    
    vmovapd %ymm8,  0(%rsp)
    vmovapd %ymm9,  32(%rsp)
    vmovapd %ymm10, 64(%rsp)
    vmovapd %ymm11, 96(%rsp)
    vmovapd %ymm12, 128(%rsp)
    vmovapd %ymm13, 160(%rsp)
    vmovapd %ymm14, 192(%rsp)
    vmovapd %ymm15, 224(%rsp)
    
    # Original stack frame layout (from entry point RSP):
    #   [orig_rsp+0]   = return address
    #   [orig_rsp+8]   = A (6th arg)
    #   [orig_rsp+16]  = B (7th arg)
    #
    # After 6 pushes (48 bytes) + subq $256, current RSP = orig_rsp - 304
    # So A is at [current_rsp + 304 + 8] = [current_rsp + 312]
    # B is at [current_rsp + 304 + 16] = [current_rsp + 320]
    
    # Save arguments to callee-saved registers
    movq    %rdi, %r12              # r12 = ni
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r14              # r14 = nk
    movq    312(%rsp), %rbx         # rbx = A
    movq    320(%rsp), %r15         # r15 = B
    movq    %r9, %r10               # r10 = C pointer
    
    # Load alpha and beta, broadcast to YMM registers
    # alpha was in xmm0, beta in xmm1
    vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha (all 8 lanes)
    vbroadcastsd %xmm1, %ymm14      # ymm14 = beta (all 8 lanes)
    
    # vzeroupper to clear upper 128 bits of all YMM registers
    vzeroupper
    
    # Initialize outer loop: i from 0 to ni-1
    xorq    %rdi, %rdi              # rdi = i = 0
    
    testq   %r12, %r12
    je      .Lend
    
.Li_loop:
    # Compute A_row = A + i * nk * 8
    movq    %r14, %rax
    imulq   %rdi, %rax
    leaq    (%rbx,%rax,8), %r11     # r11 = A + i*nk*8
    
    # Iterate over j blocks of 8
    xorq    %rsi, %rsi              # rsi = j = 0 (column offset)
    
    testq   %r13, %r13
    je      .Lnext_i
    
.Lj_loop:
    # Check if we have at least 8 columns remaining
    movq    %r13, %rax
    subq    %rsi, %rax              # rax = nj - j (remaining columns)
    cmpq    $8, %rax
    jb      .Ltail_start            # if remaining < 8, go to tail handling
    
    # Process 8-element block
    vzeroall %ymm0                   # ymm0 = 0 (accumulator)
    
    # Set up A pointer
    movq    %r11, %rcx              # rcx = A_row (points to A[i][0])
    
    # Set up B base pointer for k=0: B + j*8
    movq    %rsi, %rax
    leaq    (%r15,%rax,8), %rdx     # rdx = B + j*8
    
    # B stride = nj * 8
    movq    %r13, %rax
    imulq   $8, %rax                # rax = nj*8 = B row stride
    movq    %rax, %r9               # r9 = B stride (save for inner loop)
    
    # k loop
    xorq    %r8, %r8                # r8 = k = 0
    
.Lk_loop:
    # Load A[i][k]
    vmovsd  (%rcx), %xmm1           # xmm1 = A[i][k]
    vbroadcastsd %xmm1, %ymm1       # ymm1 = broadcast A[i][k]
    
    # Load B[k][j..j+7]: address = B + j*8 + k * (nj*8)
    # rdx = B + j*8, r9 = nj*8
    movq    %r8, %rax
    imulq   %r9, %rax               # rax = k * (nj*8)
    leaq    (%rdx,%rax), %rax       # rax = B + j*8 + k*(nj*8)
    vmovupd (%rax), %ymm2           # ymm2 = B[k][j..j+7]
    
    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = A[i][k] * B[k][j..j+7]
    vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 += ymm2
    
    # Advance A pointer
    addq    $8, %rcx
    
    # Next k
    addq    $1, %r8
    cmpq    %r14, %r8               # compare with nk
    jl      .Lk_loop
    
    # Update C[i][j..j+7]
    # C_addr = C + i*nj*8 + j*8
    movq    %r13, %rax
    imulq   %rdi, %rax
    leaq    (%r10,%rax,8), %rax     # rax = C + i*nj*8
    leaq    (%rax,%rsi,8), %rax     # rax = C + i*nj*8 + j*8
    
    vmovupd (%rax), %ymm2           # ymm2 = C[i][j..j+7]
    vmulpd  %ymm14, %ymm2, %ymm2    # ymm2 = beta * C
    vmulpd  %ymm15, %ymm0, %ymm1    # ymm1 = alpha * sum
    vaddpd  %ymm1, %ymm2, %ymm2     # ymm2 = beta*C + alpha*sum
    vmovupd %ymm2, (%rax)           # store back to C
    
    # Next j block
    addq    $8, %rsi
    jmp     .Lj_loop
    
.Ltail_start:
    # Handle remaining tail elements (1 to 7)
    # Number of remaining elements: nj - j
    movq    %r13, %rax
    subq    %rsi, %rax              # rax = num tail elements
    movq    %rax, %r9               # r9 = tail count
    
    testq   %r9, %r9
    je      .Lnext_i
    
    # For each tail element, compute scalar dot product
    xorq    %r8, %r8                # r8 = tail element index
    
.Ltail_loop:
    # Current column = j + r8
    movq    %rsi, %rax
    addq    %r8, %rax               # rax = col = j + r8
    movq    %rax, %rcx              # rcx = col (save it)
    
    # Compute dot product: sum = 0
    xorpd   %xmm0, %xmm0            # xmm0 = 0.0 (accumulator)
    
    # k loop for this column
    xorq    %rdx, %rdx              # rdx = k = 0
    
.Ltail_k_loop:
    # A[i][k]
    leaq    (%r11,%rdx,8), %rax
    vmovsd  (%rax), %xmm1           # xmm1 = A[i][k]
    
    # B[k][col] = B + k*nj*8 + col*8
    movq    %r13, %rax
    imulq   %rdx, %rax
    leaq    (%rax,%rcx,8), %rax
    leaq    (%r15,%rax,8), %rax
    vmovsd  (%rax), %xmm2           # xmm2 = B[k][col]
    
    # Multiply and accumulate
    vmulpd  %xmm1, %xmm2, %xmm2     # xmm2 = A[i][k] * B[k][col]
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 += xmm2
    
    addq    $1, %rdx
    cmpq    %r14, %rdx
    jl      .Ltail_k_loop
    
    # Update C[i][col]
    # C_addr = C + i*nj*8 + col*8
    movq    %r13, %rax
    imulq   %rdi, %rax
    leaq    (%r10,%rax,8), %rax
    leaq    (%rax,%rcx,8), %rax
    
    vmovsd  (%rax), %xmm1           # xmm1 = C[i][col]
    vmulsd  %xmm14, %xmm1, %xmm1    # xmm1 = beta * C[i][col] (use scalar multiply)
    vmulsd  %xmm15, %xmm0, %xmm2    # xmm2 = alpha * sum (use scalar multiply)
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 = beta*C + alpha*sum
    vmovsd  %xmm1, (%rax)           # store back
    
    addq    $1, %r8
    cmpq    %r9, %r8                # compare with tail count
    jb      .Ltail_loop
    
.Lnext_i:
    # Next i
    addq    $1, %rdi
    cmpq    %r12, %rdi
    jb      .Li_loop
    
.Lend:
    vzeroupper
    
    # Epilogue
    # Restore YMM8-YMM15
    vmovapd  0(%rsp),  %ymm8
    vmovapd 32(%rsp),  %ymm9
    vmovapd 64(%rsp),  %ymm10
    vmovapd 96(%rsp),  %ymm11
    vmovapd 128(%rsp), %ymm12
    vmovapd 160(%rsp), %ymm13
    vmovapd 192(%rsp), %ymm14
    vmovapd 224(%rsp), %ymm15
    
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

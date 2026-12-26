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
 */

.text
.globl gemm
.p2align 4

gemm:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save XMM8-XMM15 (callee-saved if AVX is used)
    # We'll use YMM14 and YMM15 for alpha/beta, so we need to save them
    # Also save the rest for safety
    # Each YMM is 32 bytes, 8 registers = 256 bytes
    subq    $256, %rsp
    
    # Save XMM8-XMM15 to stack
    vmovapd %xmm8,  0(%rsp)
    vmovapd %xmm9,  16(%rsp)
    vmovapd %xmm10, 32(%rsp)
    vmovapd %xmm11, 48(%rsp)
    vmovapd %xmm12, 64(%rsp)
    vmovapd %xmm13, 80(%rsp)
    vmovapd %xmm14, 96(%rsp)
    vmovapd %xmm15, 112(%rsp)
    vmovapd %xmm8,  128(%rsp)   # upper half of YMM8
    vmovapd %xmm9,  144(%rsp)
    vmovapd %xmm10, 160(%rsp)
    vmovapd %xmm11, 176(%rsp)
    vmovapd %xmm12, 192(%rsp)
    vmovapd %xmm13, 208(%rsp)
    vmovapd %xmm14, 224(%rsp)
    vmovapd %xmm15, 240(%rsp)
    
    # At this point:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # r9 = C
    # [rsp+8] = A (after pushes, offset changed)
    # [rsp+16] = B
    
    # Move arguments to callee-saved registers
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    
    # Get pointers from stack (after 6 pushes + 256 sub, original rsp was rsp+304)
    # Original arguments: A at [rsp+304+8] = [rsp+312], B at [rsp+304+16] = [rsp+320]
    # But we've already adjusted rsp, so let me recalculate.
    # Actually, after push instructions, rsp has been decremented by 48 (6 pushes).
    # Then sub $256, so total offset from original rsp is 304.
    # A was at original [rsp+8], so now at [rsp+304+8] = [rsp+312]
    # B was at original [rsp+16], so now at [rsp+304+16] = [rsp+320]
    
    movq    312(%rsp), %rbx     # rbx = A
    movq    320(%rsp), %r15     # r15 = B
    # r9 already has C
    
    # Store alpha and beta in YMM15 and YMM14 (broadcast for vector use)
    vmovsd  %xmm0, %xmm15       # low 64 bits of YMM15 = alpha
    vbroadcastsd %xmm15, %ymm15 # YMM15 = all 8 elements = alpha
    vmovsd  %xmm1, %xmm14       # low 64 bits of YMM14 = beta
    vbroadcastsd %xmm14, %ymm14 # YMM14 = all 8 elements = beta
    
    # vzeroupper to avoid state transition penalty
    vzeroupper
    
    # Initialize outer loop counter
    xorq    %rdi, %rdi          # rdi = i = 0
    
    # ni is in r12
    testq   %r12, %r12
    je      .Lend
    
.Li_loop:
    # For row i:
    # A_row = A + i * nk * 8
    # C_row = C + i * nj * 8
    
    # Compute A_row base
    leaq    (%rbx,%r14,8), %r11    # r11 = A + i*nk*8 ... wait, need to multiply by i
    # Better: A_row = rbx + rdi * r14 * 8
    movq    %r14, %rax
    imulq   %rdi, %rax
    leaq    (%rbx,%rax,8), %r11     # r11 = A_row start
    
    # C_row = r9 + rdi * r13 * 8
    movq    %r13, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r10      # r10 = C_row start
    
    # Now process each 8-column block of C
    xorq    %rsi, %rsi              # rsi = j = 0 (column offset)
    movq    %r13, %rax              # rax = nj for comparison
    
.Lj_loop:
    # Process 8 elements starting at column j
    # Initialize accumulator YMM0 = 0
    vzeroall %ymm0
    
    # Set up pointers for k-loop
    # A_ptr starts at A_row + 0
    movq    %r11, %rcx              # rcx = A_ptr = A_row
    
    # B_ptr for first k: B + j*8 (k=0, so just B + j*8)
    movq    %r15, %rax
    movq    %rsi, %rdx
    leaq    (%rax,%rdx,8), %rdx     # rdx = B + j*8 (start for k=0)
    # But we need to increment by nj*8 each k step
    
    # B_stride = nj * 8
    movq    %r13, %rax
    imulq   $8, %rax                # rax = nj * 8 = B stride
    
    # k-loop: for k = 0 to nk-1
    xorq    %rdx2, %rdx2            # can't use rdx2, let me use a different reg
    # Let me use r14 as k counter (nk is in r14, so we need to save nk differently)
    # Actually r14 = nk already. Let me use r8 as k counter.
    # r8 is available (caller-saved, we can use it)
    xorq    %r8, %r8                # r8 = k = 0
    movq    %r14, %r9                # r9 = nk (but r9 was C! Oops)
    
    # I need to be more careful with registers. Let me re-plan:
    # r12 = ni, r13 = nj, r14 = nk
    # r11 = A_row start
    # r10 = C_row start
    # rbx = A base
    # r15 = B base
    # r9 = C base (keep this)
    
    # Use r8 for k counter
    xorq    %r8, %r8
    movq    %r14, %rax              # rax = nk for comparison
    
.Lk_loop:
    # Load A[i][k] as scalar and broadcast
    vmovsd  (%rcx), %xmm1           # xmm1 = A[i][k]
    vbroadcastsd %xmm1, %ymm1       # ymm1 = broadcast of A[i][k]
    
    # Load B[k][j..j+7]
    # B_ptr = r15 + (r8 * nj + rsi) * 8
    # = B + k*nj*8 + j*8
    # We had rdx = B + j*8 initially, and stride = nj*8
    # So B_ptr = rdx + r8 * stride
    # Let me compute: B_ptr = r15 + r8*r13*8 + rsi*8
    
    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax,8), %rax
    leaq    (%rax,%rsi,8), %rax     # rax = B + k*nj*8 + j*8
    
    # Load 8 doubles from B
    vmovupd (%rax), %ymm2           # ymm2 = B[k][j..j+7] (unaligned)
    
    # Multiply: ymm2 = A[i][k] * B[k][j..j+7]
    vmulpd  %ymm1, %ymm2, %ymm2
    
    # Accumulate: ymm0 += ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    
    # Advance A_ptr
    addq    $8, %rcx
    
    # Next k
    addq    $1, %r8
    cmpq    %r8, %r14
    jl      .Lk_loop
    
    # After k-loop, update C[i][j..j+7]
    # C[i][j..j+7] = beta * C[i][j..j+7] + alpha * sum
    # C_ptr = r10 + rsi*8
    leaq    (%r10,%rsi,8), %rax     # rax = C + i*nj*8 + j*8
    
    # Load C[i][j..j+7]
    vmovupd (%rax), %ymm2           # ymm2 = C[i][j..j+7]
    
    # ymm2 = beta * C[i][j..j+7]
    vmulpd  %ymm14, %ymm2, %ymm2
    
    # ymm1 = alpha * sum = ymm15 * ymm0
    vmulpd  %ymm15, %ymm0, %ymm1
    
    # ymm2 = beta*C + alpha*sum
    vaddpd  %ymm1, %ymm2, %ymm2
    
    # Store back to C
    vmovupd %ymm2, (%rax)
    
    # Next j block
    addq    $8, %rsi
    cmpq    %rsi, %r13
    jb      .Lj_loop
    
    # Done with row i, next i
    addq    $1, %rdi
    cmpq    %rdi, %r12
    jb      .Li_loop
    
.Lend:
    vzeroupper
    
    # Epilogue: restore callee-saved registers
    # Restore XMM8-XMM15
    vmovapd 0(%rsp),   %xmm8
    vmovapd 16(%rsp),  %xmm9
    vmovapd 32(%rsp),  %xmm10
    vmovapd 48(%rsp),  %xmm11
    vmovapd 64(%rsp),  %xmm12
    vmovapd 80(%rsp),  %xmm13
    vmovapd 96(%rsp),  %xmm14
    vmovapd 112(%rsp), %xmm15
    vmovapd 128(%rsp), %xmm8
    vmovapd 144(%rsp), %xmm9
    vmovapd 160(%rsp), %xmm10
    vmovapd 176(%rsp), %xmm11
    vmovapd 192(%rsp), %xmm12
    vmovapd 208(%rsp), %xmm13
    vmovapd 224(%rsp), %xmm14
    vmovapd 240(%rsp), %xmm15
    
    addq    $256, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

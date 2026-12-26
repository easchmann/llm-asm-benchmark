    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = m
    movq    %rdx, %r14          # r14 = C
    movq    %rcx, %r15          # r15 = A

    # Keep alpha and beta in xmm registers (they're already in xmm0, xmm1)
    # We'll use xmm14 for alpha, xmm15 for beta
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    # For each row i
    xorq    %rbx, %rbx          # rbx = i = 0

.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Compute row i of C: C[i][j] for j=0..i
    # Address of C[i][0] = C + i*n*8
    movq    %rbx, %rax
    imulq   %r12, %rax          # rax = i*n
    leaq    (%r14,%rax,8), %r8  # r8 = &C[i][0]

    # Address of A[i][0] = A + i*m*8
    movq    %rbx, %rax
    imulq   %r13, %rax          # rax = i*m
    leaq    (%r15,%rax,8), %r9  # r9 = &A[i][0]

    # For each column j from 0 to i
    xorq    %r10, %r10          # r10 = j = 0

.Lcol_loop:
    cmpq    %rbx, %r10
    jg      .Lnext_row

    # Compute dot product of A[i][*] and A[j][*]
    # A[i] starts at r9, A[j] starts at A + j*m*8
    movq    %r10, %rax
    imulq   %r13, %rax          # rax = j*m
    leaq    (%r15,%rax,8), %r11 # r11 = &A[j][0]

    # Accumulate dot product in xmm0 (vector) 
    vxorpd  %ymm0, %ymm0, %ymm0

    # Process m elements of dot product
    movq    %r13, %rcx          # rcx = m
    xorq    %rdx, %rdx          # rdx = k = 0 (offset in elements)

.Ldot_loop:
    cmpq    %rcx, %rdx
    jge     .Ldot_done

    # Check if we have 4 or more elements remaining
    movq    %rcx, %rsi
    subq    %rdx, %rsi          # rsi = m - k
    cmpq    $4, %rsi
    jl      .Lscalar_loop

    # Vector: load 4 doubles from A[i] and A[j]
    vmovupd (%r9,%rdx,8), %ymm1
    vmovupd (%r11,%rdx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rdx
    jmp     .Ldot_loop

.Lscalar_loop:
    cmpq    %rcx, %rdx
    jge     .Ldot_done
    vmovsd  (%r9,%rdx,8), %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    addq    $1, %rdx
    jmp     .Lscalar_loop

.Ldot_done:
    # Reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0 now contains dot product in both lanes (same value)
    # We need just the lower scalar

    # Compute alpha * dot_product
    vmulsd  %xmm14, %xmm0, %xmm1  # xmm1 = alpha * dot_product (lower scalar)
    
    # Load C[i][j]
    movq    %r8, %rax            # rax = &C[i][0]
    movq    %r10, %rcx           # rcx = j
    vmovsd  (%rax,%rcx,8), %xmm2 # xmm2 = C[i][j]
    
    # Compute beta * C[i][j]
    vmulsd  %xmm15, %xmm2, %xmm3 # xmm3 = beta * C[i][j]

    # Add: result = alpha*dot + beta*C[i][j]
    vaddsd  %xmm1, %xmm3, %xmm4  # xmm4 = alpha*dot + beta*C[i][j]

    # Store result
    vmovsd  %xmm4, (%rax,%rcx,8)

    # Increment j
    incq    %r10
    jmp     .Lcol_loop

.Lnext_row:
    # Increment i
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size syrk, .-syrk

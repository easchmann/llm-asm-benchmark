    .globl syrk
    .text

syrk:
    # Args: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta
    # Callee-saved: rbx, r12, r13, r14, r15, r8, r9, r10, r11

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r15          # r15 = m
    movq    %rdx, %r12          # r12 = C
    movq    %rcx, %r13          # r13 = A

    # rbx = m & ~3  (number of elements that can be processed in vector part)
    movq    %r15, %rbx
    andq    $-4, %rbx

    # i = 0
    xorl    %edi, %edi

.Louter:
    cmpl    %r14d, %edi
    jge     .Ldone

    # ptr_C_i = r12 + i * n * 8
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (, %rax, 8), %rax
    addq    %r12, %rax          # rax = C + i*n*8  (row i of C)
    movq    %rax, %r8           # r8 = ptr_C_i

    # ptr_A_i = r13 + i * m * 8
    movq    %rdi, %rax
    imulq   %r15, %rax
    leaq    (, %rax, 8), %rax
    addq    %r13, %rax          # rax = A + i*m*8  (row i of A)
    movq    %rax, %r9           # r9 = ptr_A_i

    # j = 0
    xorl    %ecx, %ecx

.Ljloop:
    cmpl    %edi, %ecx
    jg      .Lnext_i

    # ptr_A_j = r13 + j * m * 8
    movq    %ecx, %rax
    imulq   %r15, %rax
    leaq    (, %rax, 8), %rax
    addq    %r13, %rax          # rax = A + j*m*8  (row j of A)
    movq    %rax, %r10          # r10 = ptr_A_j

    # Dot product of r9 (row i) and r10 (row j), length m
    # Initialize accumulator
    vpxorq  %ymm2, %ymm2, %ymm2

    # Set up pointers for vector part
    movq    %r9,  %rsi          # rsi = row i
    movq    %r10, %rdi          # rdi = row j

    # Number of vector iterations = (m & ~3) / 4
    movq    %rbx, %rdx
    shrq    $2, %rdx            # rdx = m/4 (vector iterations)

    testq   %rdx, %rdx
    je      .Lscalar_tail

.Lvec_loop:
    vmovupd (%rsi), %ymm3
    vmovupd (%rdi), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rdx
    jnz     .Lvec_loop

.Lscalar_tail:
    # Reduce ymm2 to scalar in xmm3
    vextractf128 $0, %ymm2, %xmm3       # xmm3 = [a0, a1]
    vextractf128 $1, %ymm2, %xmm2       # xmm2 = [a2, a3]
    vaddpd   %xmm3, %xmm2, %xmm3        # xmm3 = [a0+a2, a1+a3]
    vshufpd  $5, %xmm3, %xmm3, %xmm3    # xmm3 = [a1+a3, a1+a3]
    vaddsd   %xmm3, %xmm3, %xmm3        # xmm3 low = (a0+a2)+(a1+a3)

    # Scalar tail: rsi, rdi already point past vector part
    # Number of scalar elements = m - (m & ~3)
    movq    %r15, %rdx
    subq    %rbx, %rdx          # rdx = m - (m&~3)

.Lscalar_loop:
    testq   %rdx, %rdx
    je      .Lapply
    vmulsd  (%rsi), %xmm3, %xmm4
    vaddsd  (%rdi), %xmm4, %xmm3
    addq    $8, %rsi
    addq    $8, %rdi
    subq    $1, %rdx
    jmp     .Lscalar_loop

.Lapply:
    # xmm3 low = dot product
    # C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at r8 + j*8
    leaq    (%r8, %rcx, 8), %rax

    vmulsd  (%rax), %xmm1, %xmm4    # xmm4 = beta * C[i][j]
    vmovsd  %xmm3, %xmm5            # xmm5 = dot (scalar move)
    vmulsd  %xmm0, %xmm5, %xmm5     # xmm5 = alpha * dot
    vaddsd  %xmm4, %xmm5, %xmm5     # xmm5 = beta*C + alpha*dot
    vmovsd  %xmm5, (%rax)           # store result

    # j++
    addl    $1, %ecx
    jmp     .Ljloop

.Lnext_i:
    addl    $1, %edi
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

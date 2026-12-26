.text
.globl syrk
.type syrk, @function

syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11

    # Save alpha (xmm0) and beta (xmm1) in caller-saved xmm registers
    movapd %xmm0, %xmm4    # xmm4 = alpha
    movapd %xmm1, %xmm5    # xmm5 = beta

    movq %rdi, %r10        # r10 = n
    movq %rsi, %r11        # r11 = m
    mov  %rdx, %r12        # r12 = C
    mov  %rcx, %r13        # r13 = A

    xorq %rax, %rax        # i = 0
.Li_loop:
    cmpq %r10, %rax
    jge  .Ldone

    xorq %rbx, %rbx        # j = 0
.Lj_loop:
    cmpq %rax, %rbx
    jg   .Lnext_i

    # r14 = &A[i][0]
    movq %rax, %r8
    imulq %r11, %r8
    leaq (%r13, %r8, 8), %r14

    # r15 = &A[j][0]
    movq %rbx, %r8
    imulq %r11, %r8
    leaq (%r13, %r8, 8), %r15

    # ---- Dot product of A[i] (r14) and A[j] (r15), length m ----
    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = 0 (accumulator)

    # SIMD: 4 doubles per iteration
    movq %r11, %r8
    shrq $2, %r8                     # r8 = m >> 2
.Ldot_simd:
    testq %r8, %r8
    jle  .Ldot_scalar
    vmovupd (%r14), %ymm1
    vmovupd (%r15), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq $32, %r14
    addq $32, %r15
    decq %r8
    jmp  .Ldot_simd
.Ldot_scalar:
    # Handle remaining m%4 elements
    movq %r11, %r8
    movq %r11, %r9
    shrq $2, %r9
    shlq $2, %r9
    subq %r9, %r8                    # r8 = m % 4
.Ldot_scalar_loop:
    testq %r8, %r8
    jle  .Ldot_reduce
    vmovsd  (%r14), %xmm1
    vmovsd  (%r15), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq $8, %r14
    addq $8, %r15
    decq %r8
    jmp  .Ldot_scalar_loop
.Ldot_reduce:
    # Reduce ymm0 = [p0, p1, p2, p3] to scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [p2, p3]
    vaddpd   %xmm1, %xmm0, %xmm0    # xmm0 = [p0+p2, p1+p3]
    vpermilpd $1, %xmm0, %xmm1      # xmm1 = [p1+p3, p0+p2]
    vaddsd   %xmm1, %xmm0, %xmm0    # xmm0 = (p0+p2)+(p1+p3)

    # ---- Update C[i][j] = beta * C[i][j] + alpha * dot ----
    movq %rax, %r8
    imulq %r10, %r8
    leaq (%r12, %r8, 8), %r8
    leaq (%r8, %rbx, 8), %r8

    vmovsd  (%r8), %xmm1             # xmm1 = C[i][j]
    vmulsd  %xmm5, %xmm1, %xmm1     # xmm1 = beta * C[i][j]
    vmulsd  %xmm4, %xmm0, %xmm2     # xmm2 = alpha * dot
    vaddsd  %xmm2, %xmm1, %xmm1     # xmm1 = beta*C[i][j] + alpha*dot
    vmovsd  %xmm1, (%r8)

    incq %rbx
    jmp  .Lj_loop
.Lnext_i:
    incq %rax
    jmp  .Li_loop
.Ldone:
    vzeroupper
    pop  %r11
    pop  %r10
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

.size syrk, .-syrk

.globl trmm
.text
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r8          # m
    movq %rsi, %r9          # n
    movq %rdx, %r10         # A
    movq %rcx, %r11         # B

    # broadcast alpha into ymm1 / xmm1
    vbroadcastsd %xmm0, %ymm1

    xorq %r12, %r12         # k = 0
.k_loop:
    cmpq %r8, %r12
    jge .done

    # B row k pointer: B + k*n*8
    movq %r12, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r13   # r13 = &B[k][0]

    xorq %r14, %r14            # j = 0

    # vector loop over n in chunks of 4 doubles
    movq %r9, %rbp
    andq $-4, %rbp              # rbp = n rounded down to multiple of 4

.j_vec_loop:
    cmpq %rbp, %r14
    jge .j_vec_done

    vmovupd (%r13,%r14,8), %ymm2   # load B[k][j..j+3]

    # i loop: sum over i = k+1 .. m-1 of A[i][k] * B[i][j..j+3]
    movq %r12, %r15
    incq %r15                   # i = k+1
.i_vec_loop:
    cmpq %r8, %r15
    jge .i_vec_done

    # A[i][k]: A + i*m*8 + k*8
    movq %r15, %rax
    imulq %r8, %rax
    addq %r12, %rax
    leaq (%r10,%rax,8), %rcx
    vbroadcastsd (%rcx), %ymm3

    # B[i][j..j+3]: B + i*n*8 + j*8
    movq %r15, %rax
    imulq %r9, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx
    vmovupd (%rcx), %ymm4

    vfmadd231pd %ymm3, %ymm4, %ymm2   # ymm2 += ymm3*ymm4

    incq %r15
    jmp .i_vec_loop
.i_vec_done:

    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r14,8)

    addq $4, %r14
    jmp .j_vec_loop
.j_vec_done:

    # scalar tail for remaining j
.j_scalar_loop:
    cmpq %r9, %r14
    jge .j_scalar_done

    vmovsd (%r13,%r14,8), %xmm2

    movq %r12, %r15
    incq %r15
.i_scalar_loop:
    cmpq %r8, %r15
    jge .i_scalar_done

    movq %r15, %rax
    imulq %r8, %rax
    addq %r12, %rax
    leaq (%r10,%rax,8), %rcx
    vmovsd (%rcx), %xmm3

    movq %r15, %rax
    imulq %r9, %rax
    addq %r14, %rax
    leaq (%r11,%rax,8), %rcx
    vmovsd (%rcx), %xmm4

    vfmadd231sd %xmm3, %xmm4, %xmm2

    incq %r15
    jmp .i_scalar_loop
.i_scalar_done:

    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%r14,8)

    incq %r14
    jmp .j_scalar_loop
.j_scalar_done:

    incq %r12
    jmp .k_loop

.done:
    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

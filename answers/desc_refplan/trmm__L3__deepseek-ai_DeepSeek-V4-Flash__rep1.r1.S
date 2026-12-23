    .text
    .globl trmm

trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Keep original n in rbx
    movq %rsi, %rbx

    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4  (number of elements for vector loop)
    movq %rsi, %r12
    andq $-4, %r12

    # i = 0
    xorl %r13d, %r13d          # i = r13

.Lmain_row_loop:
    cmpq %rdi, %r13            # if i >= m, done
    jge .Lmain_done

    # r8 = B + 8*n*i
    movq %rcx, %r8
    movq %r13, %r15
    imulq %rbx, %r15           # n*i
    leaq (%r8,%r15,8), %r8

    # k = i+1
    movq %r13, %r14
    incq %r14                  # k = i+1

.Lmain_k_loop:
    cmpq %rdi, %r14            # if k >= m, done with k loop
    jge .Lmain_scale_row

    # broadcast A[k][i]
    movq %rdx, %rax
    movq %r14, %r10
    imulq %rdi, %r10           # k*m
    addq %r13, %r10            # +i
    vbroadcastsd (%rdx,%r10,8), %ymm2

    # r10 = B + 8*n*k
    movq %rcx, %r10
    movq %r14, %r11
    imulq %rbx, %r11           # n*k
    leaq (%rcx,%r11,8), %r10

    # vector update for j=0..r12-1 step 4
    xorl %r15d, %r15d          # j = 0
.Lmain_j_vec:
    cmpq %r12, %r15
    jge .Lmain_j_scalar

    vmovupd (%r8,%r15,8), %ymm3
    vmovupd (%r10,%r15,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r15,8)
    addq $4, %r15
    jmp .Lmain_j_vec

.Lmain_j_scalar:
    cmpq %rbx, %r15
    jge .Lmain_next_k

    vmovsd (%r8,%r15,8), %xmm3
    vmovsd (%r10,%r15,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%r15,8)
    incq %r15
    jmp .Lmain_j_scalar

.Lmain_next_k:
    incq %r14
    jmp .Lmain_k_loop

.Lmain_scale_row:
    # multiply entire row i by alpha (ymm0)
    xorl %r15d, %r15d          # j = 0
.Lmain_scale_vec:
    cmpq %r12, %r15
    jge .Lmain_scale_scalar

    vmovupd (%r8,%r15,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%r15,8)
    addq $4, %r15
    jmp .Lmain_scale_vec

.Lmain_scale_scalar:
    cmpq %rbx, %r15
    jge .Lmain_row_done

    vmovsd (%r8,%r15,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%r15,8)
    incq %r15
    jmp .Lmain_scale_scalar

.Lmain_row_done:
    incq %r13                  # i++
    jmp .Lmain_row_loop

.Lmain_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

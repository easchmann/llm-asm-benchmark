    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    push %rbx               # callee-saved, will use for row stride temp
    xor %r10d, %r10d        # i = 0

    # compute rax = n & -4 (vector length in elements, multiple of 4)
    mov %rdi, %rax
    and $-4, %rax

    # rbx = n * 8  (stride per row in bytes)
    mov %rdi, %rbx
    shl $3, %rbx            # rbx = 8*n

.row_loop:
    cmp %rdi, %r10
    jge .done

    # ymm2 = 0 (accumulate dot product for x1)
    vxorpd %ymm2, %ymm2, %ymm2

    # xmm3 = y_2[i] for scalar use
    vmovsd (%r8, %r10, 8), %xmm3

    # vector part
    xor %r11d, %r11d        # j = 0
    test %rax, %rax
    jz .scalar_start

.vec_loop:
    cmp %rax, %r11
    jge .finish_vec

    # load A[i][j..j+3] into ymm4
    vmovupd (%r9, %r11, 8), %ymm4

    # ymm5 = A * y_1[j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5

    # ymm2 += ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A * y_2[i]
    vmovupd (%rdx, %r11, 8), %ymm5
    vmovupd (%r9, %r11, 8), %ymm6
    # broadcast y_2[i] to ymm7
    vbroadcastsd (%r8, %r10, 8), %ymm7
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx, %r11, 8)

    add $4, %r11
    jmp .vec_loop

.finish_vec:
    # reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddsd %xmm4, %xmm2, %xmm0   # xmm0 = dot product scalar

.scalar_start:
    # scalar tail
    mov %rax, %r11              # j = rax (vector length)
.scalar_loop:
    cmp %rdi, %r11
    jge .row_done

    # load A[i][j]
    vmovsd (%r9, %r11, 8), %xmm4
    vmovsd (%rcx, %r11, 8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0

    # x2[j] += A[i][j] * y_2[i]  (use xmm3 scalar)
    vmovsd (%rdx, %r11, 8), %xmm5
    vmovsd (%r9, %r11, 8), %xmm6
    vmulsd %xmm3, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd %xmm5, (%rdx, %r11, 8)

    inc %r11
    jmp .scalar_loop

.row_done:
    # x1[i] += dot product
    vaddsd (%rsi, %r10, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi, %r10, 8)

    # advance row pointer
    add %rbx, %r9
    inc %r10
    jmp .row_loop

.done:
    vzeroupper
    pop %rbx
    ret
    .size mvt, .-mvt

    .text
    .globl atax
    .type atax, @function

atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # m
    mov %rsi, %r13      # n
    mov %rdx, %r14      # A
    mov %rcx, %r15      # x
    mov %r8,  %rbx      # y
    mov %r9,  %rbp      # tmp

    # zero y[0..n-1]
    xorpd %xmm0, %xmm0
    mov %r13, %rax
    xor %rcx, %rcx
.Lzero_loop:
    cmp %rax, %rcx
    jge .Lzero_done
    movsd %xmm0, (%rbx, %rcx, 8)
    inc %rcx
    jmp .Lzero_loop
.Lzero_done:

    # n4 = n rounded down to multiple of 4
    mov %r13, %rdx
    and $-4, %rdx

    xor %r8, %r8        # i = 0
.Louter_loop:
    cmp %r12, %r8
    jge .Louter_done

    # r9 = A + i*n*8  (row pointer)
    mov %r8, %rax
    imul %r13, %rax
    lea (%r14, %rax, 8), %r9

    # compute dot = row . x
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rcx, %rcx
.Ldot_vec_loop:
    cmp %rdx, %rcx
    jge .Ldot_vec_done
    vmovupd (%r9, %rcx, 8), %ymm1
    vmovupd (%r15, %rcx, 8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $4, %rcx
    jmp .Ldot_vec_loop
.Ldot_vec_done:

    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ldot_scalar_loop:
    cmp %r13, %rcx
    jge .Ldot_scalar_done
    movsd (%r9, %rcx, 8), %xmm1
    movsd (%r15, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .Ldot_scalar_loop
.Ldot_scalar_done:

    # tmp[i] = sum
    movsd %xmm0, (%rbp, %r8, 8)

    # broadcast sum for vectorized axpy
    vbroadcastsd %xmm0, %ymm3

    # y[j] += sum * row[j]
    xor %rcx, %rcx
.Laxpy_vec_loop:
    cmp %rdx, %rcx
    jge .Laxpy_vec_done
    vmovupd (%r9, %rcx, 8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vmovupd (%rbx, %rcx, 8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx, %rcx, 8)
    add $4, %rcx
    jmp .Laxpy_vec_loop
.Laxpy_vec_done:

.Laxpy_scalar_loop:
    cmp %r13, %rcx
    jge .Laxpy_scalar_done
    movsd (%r9, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rbx, %rcx, 8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rbx, %rcx, 8)
    inc %rcx
    jmp .Laxpy_scalar_loop
.Laxpy_scalar_done:

    inc %r8
    jmp .Louter_loop

.Louter_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax

    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
trmm:
    push %rbx
    push %r12
    push %r13
    push %r14

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4  (vector count)
    mov %rsi, %r12
    and $-4, %r12

    # r14 = i (row index)
    xor %r14, %r14

.Lrow_loop:
    cmp %rdi, %r14
    jge .Ldone

    # Compute B_row_i pointer: r8 = B + 8*n*i
    mov %r14, %rax
    imul %rsi, %rax
    lea (%rcx,%rax,8), %r8    # r8 = &B[i][0]

    # k = i+1
    lea 1(%r14), %r11

.Lk_loop_check:
    cmp %rdi, %r11
    jge .Lscale_row

    # Compute A[k][i] address: A + 8*(k*m + i)
    mov %r11, %rax
    imul %rdi, %rax
    add %r14, %rax
    shl $3, %rax
    add %rdx, %rax
    vbroadcastsd (%rax), %ymm2

    # Compute B_row_k pointer: r10 = B + 8*n*k
    mov %r11, %rax
    imul %rsi, %rax
    lea (%rcx,%rax,8), %r10

    # Vector part: j = 0 to r12 step 4
    xor %ebx, %ebx
.Lvec_loop:
    cmp %r12, %rbx
    jge .Lscalar_loop

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vfmadd231pd %ymm2, %ymm4, %ymm3   # ymm3 = ymm3 + A[k][i] * B[k][j]
    vmovupd %ymm3, (%r8,%rbx,8)

    add $4, %rbx
    jmp .Lvec_loop

.Lscalar_loop:
    cmp %rsi, %rbx
    jge .Lk_done

    movsd (%r8,%rbx,8), %xmm3
    movsd (%r10,%rbx,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r8,%rbx,8)

    inc %rbx
    jmp .Lscalar_loop

.Lk_done:
    inc %r11
    jmp .Lk_loop_check

.Lscale_row:
    # Scale row by alpha
    xor %ebx, %ebx
.Lscale_vec:
    cmp %r12, %rbx
    jge .Lscale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    add $4, %rbx
    jmp .Lscale_vec

.Lscale_scalar:
    cmp %rsi, %rbx
    jge .Lrow_done

    movsd (%r8,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%rbx,8)

    inc %rbx
    jmp .Lscale_scalar

.Lrow_done:
    inc %r14
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .globl spmv
    .type spmv, @function
    .text

spmv:
    # %rdi = nrows, %rsi = ncols, %rdx = rowptr, %rcx = col, %r8 = val, %r9 = x
    # 8(%rsp) = y
    pushq  %r12
    movq   8(%rsp), %r12

    testq  %rdi, %rdi
    jle    .Ldone

.Lrow_loop:
    movq   (%rdx), %r10
    movq   8(%rdx), %r11
    vxorpd %ymm0, %ymm0

.Linner_4:
    leaq   4(%r10), %r13
    cmpq   %r13, %r11
    jge    .Linner_rem
    vmovupd 8(%rcx,%r10,8), %ymm1
    vgatherqpd (%r9), %ymm1, %ymm2
    vmovupd 8(%r8,%r10,8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0
    addq   $4, %r10
    jmp    .Linner_4

.Linner_rem:
.Linner_1:
    cmpq   %r10, %r11
    jge    .Linner_done
    movq   8(%rcx,%r10,8), %r14
    vmovsd 8(%r9,%r14,8), %ymm2
    vmovsd 8(%r8,%r10,8), %ymm3
    vfmadd231sd %ymm3, %ymm2, %ymm0
    incq   %r10
    jmp    .Linner_1

.Linner_done:
    vmovsd %ymm0, (%r12)
    addq   $8, %rdx
    addq   $8, %r12
    decq   %rdi
    jnz    .Lrow_loop

.Ldone:
    popq   %r12
    vzeroupper
    ret

    .size spmv, .-spmv

# ---------------------------------------------------------------------------
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse-matrix / dense-vector product:
#   y[i] = sum_k val[k] * x[col[k]]   for rowptr[i] <= k < rowptr[i+1]
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX2 (vgatherqpd handles 64-bit column indices directly).
# ---------------------------------------------------------------------------
    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     56(%rsp), %rbp          # rbp = y  (7th argument, on the stack)
    mov     %rdx, %r12              # r12 = cursor into rowptr (rowptr[i])
    xor     %ebx, %ebx              # rbx = i = 0

    # ymm15 = all ones; serves as the (full) write mask for the gathers
    vpxor   %ymm14, %ymm14, %ymm14
    vpcmpeqq %ymm14, %ymm14, %ymm15

.Lrow:
    cmp     %rdi, %rbx              # i < nrows ?
    jge     .Ldone

    mov     (%r12), %r11            # r11 = k = rowptr[i]
    mov     8(%r12), %r15           # r15 = end = rowptr[i+1]
    lea     (%rcx,%r11,8), %r13     # r13 = &col[k]
    lea     (%r8,%r11,8), %r14      # r14 = &val[k]
    add     $16, %r12               # advance rowptr cursor to rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # s = 0.0  (low lane of ymm0)

    # ---- vector body: 4 nonzeros at a time ----
.Lvec:
    lea     4(%r11), %rsi
    cmp     %r15, %rsi
    jg      .Lrem                   # fewer than 4 nonzeros left
    vmovdqu (%r13), %ymm4                              # 4 column indices
    vgatherqpd %ymm15, (%r9,%ymm4,8), %ymm3            # ymm3 = x[col[k..k+3]]
    vmovupd (%r14), %ymm2                              # val[k..k+3]
    vmulpd  %ymm2, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $4, %r11
    add     $32, %r13
    add     $32, %r14
    jmp     .Lvec

    # ---- scalar tail: up to 3 remaining nonzeros ----
.Lrem:
    cmp     %r15, %r11
    jge     .Lstore
    mov     (%r13), %rdx            # column index col[k]
    vmovsd  (%r14), %xmm1           # val[k]
    vmovsd  (%r9,%rdx,8), %xmm2    # x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    inc     %r11
    add     $8, %r13
    add     $8, %r14
    jmp     .Lrem

.Lstore:
    vmovsd  %xmm0, (%rbp)          # y[i] = s
    add     $8, %rbp
    inc     %rbx
    jmp     .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   spmv, .-spmv

    .text
    .globl  mvt
    .type   mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#   r10 = i (row index), r11 = j (column index)
#   rax = n & -4 (vector loop bound)
#   r9  advances to the current row of A
#   ymm2 = dot product accumulator, ymm3 = y_2[i] broadcast
#   ymm4, ymm5 = temporaries (xmm4, xmm5 in the scalar tail)

mvt:
    movq        %rdi, %rax
    andq        $-4, %rax               # rax = n & ~3
    xorl        %r10d, %r10d            # i = 0

.row_loop:
    cmpq        %rdi, %r10
    jge         .done                   # while (i < n)

    vxorpd      %ymm2, %ymm2, %ymm2     # sum = 0 (4 lanes)
    vbroadcastsd (%r8,%r10,8), %ymm3    # y_2[i] in all lanes
    xorl        %r11d, %r11d            # j = 0

.vec_loop:
    cmpq        %rax, %r11
    jge         .vec_done               # while (j < n & ~3)

    vmovupd     (%r9,%r11,8), %ymm4     # A[i][j..j+3]
    vmovupd     (%rcx,%r11,8), %ymm5    # y_1[j..j+3]
    vmulpd      %ymm4, %ymm5, %ymm5
    vaddpd      %ymm5, %ymm2, %ymm2     # sum += A[i][j..] * y_1[j..]

    vmulpd      %ymm4, %ymm3, %ymm4     # A[i][j..] * y_2[i]
    vmovupd     (%rdx,%r11,8), %ymm5
    vaddpd      %ymm4, %ymm5, %ymm5
    vmovupd     %ymm5, (%rdx,%r11,8)    # x2[j..] += A[i][j..] * y_2[i]

    addq        $4, %r11
    jmp         .vec_loop
.vec_done:

    # horizontal reduction of ymm2 into xmm2 (lane 0)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd      %xmm4, %xmm2, %xmm2
    vunpckhpd   %xmm2, %xmm2, %xmm4
    vaddsd      %xmm4, %xmm2, %xmm2     # xmm2[0] = total so far

.scalar_loop:
    cmpq        %rdi, %r11
    jge         .scalar_done            # while (j < n)

    vmovsd      (%r9,%r11,8), %xmm4     # A[i][j]
    vmulsd      (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd      %xmm5, %xmm2, %xmm2     # sum += A[i][j] * y_1[j]

    vmulsd      %xmm3, %xmm4, %xmm4     # A[i][j] * y_2[i] (lane 0)
    vaddsd      (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd      %xmm4, (%rdx,%r11,8)    # x2[j] += A[i][j] * y_2[i]

    incq        %r11
    jmp         .scalar_loop
.scalar_done:

    vaddsd      (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd      %xmm2, (%rsi,%r10,8)    # x1[i] += sum

    leaq        (%r9,%rdi,8), %r9       # advance A row pointer by 8*n
    incq        %r10
    jmp         .row_loop

.done:
    vzeroupper
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits

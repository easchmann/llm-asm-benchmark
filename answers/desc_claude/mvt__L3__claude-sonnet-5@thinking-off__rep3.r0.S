# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]
# x2[j] += sum_i A[i*n+j] * y_2[i]
#
# Arguments (SysV):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

.text
.globl mvt
.type mvt, @function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    # --- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ---
    xorq    %r10, %r10              # r10 = i

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Lpart2_init

    # row pointer = A + i*n*8
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r11      # r11 = A row pointer

    xorq    %rbx, %rbx              # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator

    movq    %rdi, %r12
    andq    $-4, %r12               # n rounded down to multiple of 4

.Lcol_loop_vec:
    cmpq    %r12, %rbx
    jge     .Lcol_loop_tail_init

    vmovupd (%r11,%rbx,8), %ymm1
    vmovupd (%rcx,%rbx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rbx
    jmp     .Lcol_loop_vec

.Lcol_loop_tail_init:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0     # scalar sum in low of xmm0

.Lcol_loop_tail:
    cmpq    %rdi, %rbx
    jge     .Lrow_done

    vmovsd  (%r11,%rbx,8), %xmm1
    vmovsd  (%rcx,%rbx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rbx
    jmp     .Lcol_loop_tail

.Lrow_done:
    vmovsd  (%rsi,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    incq    %r10
    jmp     .Lrow_loop

.Lpart2_init:
    # --- Part 2: x2[j] += sum_i A[i*n+j] * y_2[i] ---
    xorq    %r10, %r10              # i = 0

.Lpart2_row_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r11      # r11 = A row pointer (row i)

    vmovsd  (%r8,%r10,8), %xmm3     # y_2[i]
    vmovddup %xmm3, %xmm3           # broadcast to both lanes (sd use)
    vbroadcastsd (%r8,%r10,8), %ymm3  # broadcast y_2[i] to ymm

    xorq    %rbx, %rbx
    movq    %rdi, %r12
    andq    $-4, %r12

.Lpart2_col_vec:
    cmpq    %r12, %rbx
    jge     .Lpart2_col_tail

    vmovupd (%r11,%rbx,8), %ymm1        # A[i, j..j+3]
    vmovupd (%rdx,%rbx,8), %ymm2        # x2[j..j+3]
    vfmadd231pd %ymm1, %ymm3, %ymm2
    vmovupd %ymm2, (%rdx,%rbx,8)

    addq    $4, %rbx
    jmp     .Lpart2_col_vec

.Lpart2_col_tail:
    cmpq    %rdi, %rbx
    jge     .Lpart2_row_done

    vmovsd  (%r11,%rbx,8), %xmm1
    vmovsd  (%rdx,%rbx,8), %xmm2
    vfmadd231sd %xmm1, %xmm3, %xmm2
    vmovsd  %xmm2, (%rdx,%rbx,8)

    incq    %rbx
    jmp     .Lpart2_col_tail

.Lpart2_row_done:
    incq    %r10
    jmp     .Lpart2_row_loop

.Ldone:
    vzeroupper
    ret

.size mvt, .-mvt

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V AMD64 args: n=%rdi, x1=%rsi, x2=%rdx, y_1=%rcx, y_2=%r8, A=%r9
#
# NOTE: a 256-bit (ymm) packed-double instruction handles only 4 doubles,
# so each 8-wide block is done with two ymm chunks (offsets 0 and 32).
#
# Part 1: x1[i] += sum_j A[i*n + j] * y_1[j]      (dot product per row)
# Part 2: x2[i] += sum_j A[j*n + i] * y_2[j]      (done row-wise:
#          for each row j: x2[i] += A[j*n + i] * y_2[j], cache friendly)

    .text
    .globl mvt
    .type  mvt, @function
mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12            # r12 = n
    mov  %rsi, %r13            # r13 = x1
    mov  %rcx, %r14            # r14 = y_1
    mov  %r9,  %r15            # r15 = A

    /* ------------------- Part 1 ------------------- */
    xor  %ebx, %ebx            # i = 0
.Lpart1_row:
    cmp  %r12, %rbx
    jae  .Lpart1_done

    mov  %r12, %r10
    imul %rbx, %r10            # r10 = i*n (elements)
    lea  (%r15,%r10,8), %r10   # r10 = pointer to row i of A

    vxorpd %ymm0, %ymm0, %ymm0 # vector accumulator, lanes j..j+3
    vxorpd %ymm1, %ymm1, %ymm1 # vector accumulator, lanes j+4..j+7
    vxorpd %xmm6, %xmm6, %xmm6 # scalar accumulator (remainder)

    mov  %r12, %r11
    and  $-8, %r11             # r11 = n rounded down to multiple of 8
    xor  %ecx, %ecx            # j = 0
.Lpart1_vec:
    cmp  %r11, %rcx
    jae  .Lpart1_tail
    vmovupd    (%r14,%rcx,8), %ymm3        # y_1[j .. j+3]
    vmulpd     (%r10,%rcx,8), %ymm3, %ymm3
    vaddpd     %ymm3, %ymm0, %ymm0
    vmovupd 32(%r14,%rcx,8), %ymm4        # y_1[j+4 .. j+7]
    vmulpd  32(%r10,%rcx,8), %ymm4, %ymm4
    vaddpd     %ymm4, %ymm1, %ymm1
    addq $8, %rcx
    jmp  .Lpart1_vec
.Lpart1_tail:
    cmp  %r12, %rcx
    jae  .Lpart1_fin
    vmovsd (%r10,%rcx,8), %xmm3
    vmulsd (%r14,%rcx,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm6, %xmm6
    inc  %rcx
    jmp  .Lpart1_tail
.Lpart1_fin:
    vaddpd    %ymm1, %ymm0, %ymm0         # lanes: [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm3         # [s2, s3]
    vaddpd    %xmm3, %xmm0, %xmm0         # [s0+s2, s1+s3]
    vpermilpd $1, %xmm0, %xmm4            # [s1+s3, s0+s2]
    vaddsd    %xmm4, %xmm0, %xmm0         # full dot product
    vaddsd    %xmm6, %xmm0, %xmm0         # add remainder part
    vaddsd    (%r13,%rbx,8), %xmm0, %xmm0
    vmovsd    %xmm0, (%r13,%rbx,8)        # x1[i] += dot

    inc  %rbx
    jmp  .Lpart1_row
.Lpart1_done:

    /* ------------------- Part 2 ------------------- */
    # %rdx still holds x2, %r8 still holds y_2, %r9 still holds A

    xor  %ebx, %ebx            # j = 0
.Lpart2_row:
    cmp  %r12, %rbx
    jae  .Lpart2_done

    mov  %r12, %r10
    imul %rbx, %r10            # r10 = j*n (elements)
    lea  (%r9,%r10,8), %r10    # r10 = pointer to row j of A

    vbroadcastsd (%r8,%rbx,8), %ymm4   # y_2[j] in all lanes

    mov  %r12, %r11
    and  $-8, %r11
    xor  %ecx, %ecx            # i = 0
.Lpart2_vec:
    cmp  %r11, %rcx
    jae  .Lpart2_tail
    vmovupd    (%rdx,%rcx,8), %ymm0       # x2[i .. i+3]
    vmulpd     (%r10,%rcx,8), %ymm4, %ymm1
    vaddpd     %ymm1, %ymm0, %ymm0
    vmovupd    %ymm0, (%rdx,%rcx,8)
    vmovupd 32(%rdx,%rcx,8), %ymm2       # x2[i+4 .. i+7]
    vmulpd  32(%r10,%rcx,8), %ymm4, %ymm5
    vaddpd     %ymm5, %ymm2, %ymm2
    vmovupd    %ymm2, 32(%rdx,%rcx,8)
    addq $8, %rcx
    jmp  .Lpart2_vec
.Lpart2_tail:
    cmp  %r12, %rcx
    jae  .Lpart2_next
    vmovsd (%rdx,%rcx,8), %xmm0
    vmulsd (%r10,%rcx,8), %xmm4, %xmm1 # low lane of ymm4 == y_2[j]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rcx,8)
    inc  %rcx
    jmp  .Lpart2_tail
.Lpart2_next:
    inc  %rbx
    jmp  .Lpart2_row
.Lpart2_done:

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size mvt, .-mvt

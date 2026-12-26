# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# s = A^T * r   (length m, s[j] = sum_i A[i*m+j] * r[i])
# q = A * p     (length n, q[i] = sum_j A[i*m+j] * p[j])
#
# Args (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   stack: r (8th arg)

.globl bicg
.text

bicg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12        # m
    mov     %rsi, %r13        # n
    mov     %rdx, %r14        # A
    mov     %rcx, %r15        # s
    mov     %r8,  %rbx        # q
    mov     %r9,  %rbp        # p
    mov     16(%rsp), %r10    # r  (after 6 pushes: return addr at 0, r at 8... wait)

    # Stack layout at entry to bicg (before pushes):
    #   [rsp+0]  = return address
    #   [rsp+8]  = r (7th integer arg, 8th overall counting m,n,A,s,q,p,r)
    # After 6 pushes (48 bytes), r is at [rsp+48+8] = [rsp+56]
    mov     56(%rsp), %r10    # r

    # First zero s (length m)
    xorps   %xmm0, %xmm0
    xor     %rcx, %rcx
.zero_s_loop:
    cmp     %r12, %rcx
    jge     .zero_s_done
    movsd   %xmm0, (%r15,%rcx,8)
    inc     %rcx
    jmp     .zero_s_loop
.zero_s_done:

    # Main loop over rows i = 0..n-1
    xor     %r8, %r8          # i = 0
.row_loop:
    cmp     %r13, %r8
    jge     .done

    # row pointer: A + i*m*8
    mov     %r8, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %r9   # r9 = row pointer for this i

    # load r[i], broadcast into ymm
    vmovsd  (%r10,%r8,8), %xmm1
    vbroadcastsd %xmm1, %ymm2    # ymm2 = r[i] broadcast

    vxorpd  %ymm3, %ymm3, %ymm3  # accumulator for q[i] = sum_j A[i,j]*p[j]

    xor     %rcx, %rcx          # j = 0
    mov     %r12, %rdx
    and     $-4, %rdx            # m rounded down to multiple of 4
.col_loop_vec:
    cmp     %rdx, %rcx
    jge     .col_loop_vec_done

    # load A[i, j..j+3]
    vmovupd (%r9,%rcx,8), %ymm4

    # q accumulation: ymm4 * p[j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3

    # s accumulation: s[j..j+3] += A[i,j..j+3] * r[i]
    vmovupd (%r15,%rcx,8), %ymm6
    vfmadd231pd %ymm4, %ymm2, %ymm6
    vmovupd %ymm6, (%r15,%rcx,8)

    add     $4, %rcx
    jmp     .col_loop_vec
.col_loop_vec_done:

    # horizontal sum of ymm3 into scalar
    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3   # xmm3[0] = sum

    # scalar remainder loop for j
.col_loop_scalar:
    cmp     %r12, %rcx
    jge     .col_loop_scalar_done

    vmovsd  (%r9,%rcx,8), %xmm4      # A[i,j]
    vmovsd  (%rbp,%rcx,8), %xmm5     # p[j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3      # accumulate into q sum

    vmovsd  (%r15,%rcx,8), %xmm6     # s[j]
    vfmadd231sd %xmm4, %xmm1, %xmm6  # s[j] += A[i,j]*r[i]
    vmovsd  %xmm6, (%r15,%rcx,8)

    inc     %rcx
    jmp     .col_loop_scalar
.col_loop_scalar_done:

    vmovsd  %xmm3, (%rbx,%r8,8)     # q[i] = sum

    inc     %r8
    jmp     .row_loop

.done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

        .text
        .globl  mvt
        .type   mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A
#
# x1 = x1 + A * y_1
# x2 = x2 + A^T * y_2   (computed as: for each row j, x2[i] += A[j*n+i]*y_2[j] for all i)

mvt:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12      # n
        mov     %rsi, %r13      # x1
        mov     %rdx, %r14      # x2
        mov     %rcx, %r15      # y_1
        mov     %r8,  %rbx      # y_2
        mov     %r9,  %rbp      # A

        test    %r12, %r12
        jle     .Lall_done

        #########################################################
        # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]
        #########################################################
        xor     %r10, %r10             # i = 0
.L1_outer:
        cmp     %r10, %r12
        jge     .L1_done

        mov     %rax, %r10
        imul    %r12, %rax             # rax = i*n
        lea     (%rbp,%rax,8), %r9     # r9 = row pointer A + i*n*8

        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %rcx, %rcx             # j = 0
        mov     %r12, %rdx
        and     $-4, %rdx               # rdx = n rounded down to multiple of 4

.L1_vec:
        cmp     %rdx, %rcx
        jge     .L1_vec_done
        vmovupd (%r9,%rcx,8), %ymm1
        vmovupd (%r15,%rcx,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        add     $4, %rcx
        jmp     .L1_vec
.L1_vec_done:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

.L1_tail:
        cmp     %r12, %rcx
        jge     .L1_tail_done
        vmovsd  (%r9,%rcx,8), %xmm1
        vmovsd  (%r15,%rcx,8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rcx
        jmp     .L1_tail
.L1_tail_done:
        vmovsd  (%r13,%r10,8), %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%r10,8)

        inc     %r10
        jmp     .L1_outer
.L1_done:

        #########################################################
        # Loop 2: x2[i] += sum_j A[j*n+i] * y_2[j]
        # computed row-wise: for each j, x2[0..n-1] += A[j,:] * y_2[j]
        #########################################################
        xor     %r10, %r10             # j = 0
.L2_outer:
        cmp     %r10, %r12
        jge     .L2_done

        mov     %rax, %r10
        imul    %r12, %rax             # rax = j*n
        lea     (%rbp,%rax,8), %r9     # r9 = row pointer A + j*n*8

        vbroadcastsd (%rbx,%r10,8), %ymm0   # ymm0 = y_2[j] broadcast

        xor     %rcx, %rcx             # i = 0
        mov     %r12, %rdx
        and     $-4, %rdx

.L2_vec:
        cmp     %rdx, %rcx
        jge     .L2_vec_done
        vmovupd (%r9,%rcx,8), %ymm1
        vmovupd (%r14,%rcx,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r14,%rcx,8)
        add     $4, %rcx
        jmp     .L2_vec
.L2_vec_done:

.L2_tail:
        cmp     %r12, %rcx
        jge     .L2_tail_done
        vmovsd  (%r9,%rcx,8), %xmm1
        vmovsd  (%r14,%rcx,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r14,%rcx,8)
        inc     %rcx
        jmp     .L2_tail
.L2_tail_done:

        inc     %r10
        jmp     .L2_outer
.L2_done:

.Lall_done:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mvt, .-mvt

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# s = A^T * r   (length m)
# q = A * p     (length n)
#
# Args (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   r (vector) passed on stack at [rbp+16] after prologue setup
#
# We'll move things into stable registers early.

.globl bicg
.type bicg, @function

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
    push    %rsi
    # stack now 16-byte aligned check not critical since no calls

    # save args
    mov     %rdi, %r12      # m
    mov     %rsi, %r13      # n
    mov     %rdx, %r14      # A
    mov     %rcx, %r15      # s
    mov     %r8,  %rbx      # q
    mov     %r9,  %r10      # p
    mov     16(%rbp), %r11  # r  (first stack arg, after saved rbp and return addr)

    # ---- Step 1: zero s[0..m-1] ----
    xor     %rax, %rax
    vxorpd  %xmm0, %xmm0, %xmm0
init_s_loop:
    cmp     %r12, %rax
    jge     init_s_done
    movsd   %xmm0, (%r15,%rax,8)
    inc     %rax
    jmp     init_s_loop
init_s_done:

    # ---- Step 2: for each row i in [0,n): 
    #   q[i] = dot(A[i,:], p[:])
    #   s[:] += A[i,:] * r[i]
    xor     %r9, %r9        # i = 0  (reuse r9, p ptr saved in r10)
row_loop:
    cmp     %r13, %r9
    jge     row_done

    # row base pointer = A + i*m*8
    mov     %r9, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %rcx   # rcx = row pointer into A

    # load r[i] into scalar for broadcasting
    movsd   (%r11,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm1     # ymm1 = r[i] broadcast

    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator for dot product (q[i])

    xor     %rdx, %rdx            # j = 0
    mov     %r12, %r8
    and     $~3, %r8               # m rounded down to multiple of 4
col_loop_vec:
    cmp     %r8, %rdx
    jge     col_loop_vec_done

    vmovupd (%rcx,%rdx,8), %ymm3        # A[i, j..j+3]
    vmovupd (%r10,%rdx,8), %ymm4        # p[j..j+3]

    # q accumulation: acc += A*p
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s[j..j+3] += A[i,j..j+3] * r[i]
    vmovupd (%r15,%rdx,8), %ymm6
    vmulpd  %ymm3, %ymm1, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r15,%rdx,8)

    add     $4, %rdx
    jmp     col_loop_vec
col_loop_vec_done:

    # horizontal sum of ymm2 into scalar
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # xmm2 low = partial sum

    movsd   %xmm2, %xmm0          # move partial dot sum to xmm0 for scalar tail accumulation

col_loop_scalar:
    cmp     %r12, %rdx
    jge     col_loop_scalar_done

    movsd   (%rcx,%rdx,8), %xmm3      # A[i,j]
    movsd   (%r10,%rdx,8), %xmm4      # p[j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm0              # accumulate into q sum

    movsd   (%rcx,%rdx,8), %xmm5      # A[i,j] again
    mulsd   %xmm1, %xmm5              # * r[i]  (xmm1 low lane has r[i])
    movsd   (%r15,%rdx,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r15,%rdx,8)

    inc     %rdx
    jmp     col_loop_scalar
col_loop_scalar_done:

    movsd   %xmm0, (%rbx,%r9,8)   # q[i] = sum

    inc     %r9
    jmp     row_loop

row_done:

    pop     %rsi
    pop     %rdi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret

.size bicg, .-bicg

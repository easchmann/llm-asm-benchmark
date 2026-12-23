# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# SysV AMD64 arguments: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p,
#                       7th argument r at 8(%rsp) on entry.
# Requires AVX (VEX-encoded SSE/AVX only; no FMA, no AVX-512).
#
# Note: s[j] updates are performed in exactly the same order as the
# reference. The dot product for q[i] is vectorized with four partial
# sums, so its rounding may differ slightly from strict left-to-right
# summation.

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Register assignments
        #   r12 = m, r13 = n, r14 = A, rbx = s, rbp = q,
        #   r15 = p, r10 = r, rdi = current row pointer of A, r11 = i
        mov     %rdi, %r12
        mov     %rsi, %r13
        mov     %rdx, %r14
        mov     %rcx, %rbx
        mov     %r8,  %rbp
        mov     %r9,  %r15
        mov     56(%rsp), %r10          # 7th argument: r

        # ---- s[0..m-1] = 0.0 ----
        xor     %eax, %eax              # j = 0
        vxorpd  %ymm0, %ymm0, %ymm0
zero_s_vec:
        lea     4(%rax), %rdx
        cmp     %r12, %rdx
        jg      zero_s_tail
        vmovupd %ymm0, (%rbx,%rax,8)
        add     $4, %rax
        jmp     zero_s_vec
zero_s_tail:
        cmp     %r12, %rax
        jge     zero_s_done
        vmovsd  %xmm0, (%rbx,%rax,8)
        inc     %rax
        jmp     zero_s_tail
zero_s_done:

        # ---- outer loop over rows i ----
        xor     %r11, %r11              # i = 0
        mov     %r14, %rdi              # rowA = A
row_loop:
        cmp     %r13, %r11
        jge     all_done

        vbroadcastsd (%r10,%r11,8), %ymm1   # ymm1 = r[i] (all lanes)
        vxorpd  %ymm2, %ymm2, %ymm2         # vector accumulator for q[i]
        xor     %eax, %eax                  # j = 0

        # vector body: 4 elements per iteration
vec_loop:
        lea     4(%rax), %rdx
        cmp     %r12, %rdx
        jg      vec_reduce
        vmovupd (%rdi,%rax,8), %ymm3        # A[i][j..j+3]
        vmulpd  %ymm1, %ymm3, %ymm4         # r[i] * A
        vaddpd  (%rbx,%rax,8), %ymm4, %ymm4 # + s[j..j+3]
        vmovupd %ymm4, (%rbx,%rax,8)        # store s
        vmovupd (%r15,%rax,8), %ymm5        # p[j..j+3]
        vmulpd  %ymm5, %ymm3, %ymm5         # A * p
        vaddpd  %ymm5, %ymm2, %ymm2         # accumulate q partials
        add     $4, %rax
        jmp     vec_loop

        # horizontal reduction of ymm2 into lane 0 of xmm2
vec_reduce:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2

        # scalar tail
scalar_loop:
        cmp     %r12, %rax
        jge     row_done
        vmovsd  (%rdi,%rax,8), %xmm3        # A[i][j]
        vmulsd  %xmm1, %xmm3, %xmm4         # r[i] * A
        vaddsd  (%rbx,%rax,8), %xmm4, %xmm4 # + s[j]
        vmovsd  %xmm4, (%rbx,%rax,8)
        vmovsd  (%r15,%rax,8), %xmm5        # p[j]
        vmulsd  %xmm5, %xmm3, %xmm5         # A * p
        vaddsd  %xmm5, %xmm2, %xmm2
        inc     %rax
        jmp     scalar_loop

row_done:
        vmovsd  %xmm2, (%rbp,%r11,8)        # q[i] = accumulated value
        lea     (%rdi,%r12,8), %rdi         # rowA += m * sizeof(double)
        inc     %r11
        jmp     row_loop

all_done:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits

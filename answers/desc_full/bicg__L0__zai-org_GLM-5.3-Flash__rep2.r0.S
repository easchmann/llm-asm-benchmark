# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s[i] = 0 for i in [0,m)
# for i in [0,n):
#   q[i] = 0
#   for j in [0,m):
#     s[j] += r[i] * A[i*m+j]
#     q[i] += A[i*m+j] * p[j]

    .text
    .globl  bicg
    .p2align 4
bicg:
    push    %rbp
    push    %rbx
    # Stack layout after pushes:
    #   0(%rsp) = rbx, 8(%rsp) = rbp, 16(%rsp) = retaddr, 24(%rsp) = r
    mov     %rdi, %r10              # r10 = m
    mov     %rcx, %rbx              # rbx = s base
    mov     %r9,  %rbp              # rbp = p base
    mov     24(%rsp), %r11          # r11 = r base

    # ------------------------------------------------------------------
    # Zero s[0 .. m-1]
    # ------------------------------------------------------------------
    vxorps  %ymm0, %ymm0, %ymm0
    mov     %r10, %rax              # count = m
.Lzero4:
    cmp     $4, %rax
    jl      .Lzero_tail
    vmovupd %ymm0, (%rcx)
    add     $32, %rcx
    sub     $4, %rax
    jmp     .Lzero4
.Lzero_tail:
    test    %rax, %rax
    jz      .Lzero_done
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    dec     %rax
    jmp     .Lzero_tail
.Lzero_done:

    # ------------------------------------------------------------------
    # Main loop over rows i = 0 .. n-1
    #   rdx = &A[i*m],  rcx = running s pointer,  r9 = running p pointer,
    #   r8  = &q[i],    r11 = &r[i]
    # ------------------------------------------------------------------
.Louter:
    vxorpd  %ymm4, %ymm4, %ymm4     # 4-lane accumulator for q[i]
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar accumulator for q[i] tail
    vmovsd  (%r11), %xmm6           # xmm6 = r[i]
    mov     %rdx, %rax              # rax = &A[i*m]
    mov     %rbx, %rcx              # rcx = s (restart each row)
    mov     %rbp, %r9               # r9  = p (restart each row)
    mov     %r10, %rdi              # rdi = j counter = m

    # ---- vectorized inner loop: 4 columns at a time ----
.Lin4:
    cmp     $4, %rdi
    jl      .Lintail
    vmovupd (%rax), %ymm0           # A[i*m+j .. j+3]
    vbroadcastsd (%r11), %ymm1      # r[i]
    vmulpd  %ymm0, %ymm1, %ymm1     # r[i] * A
    vmovupd (%rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)           # s[j] += r[i]*A
    vmovupd (%r9), %ymm3            # p[j .. j+3]
    vmulpd  %ymm0, %ymm3, %ymm3     # A * p
    vaddpd  %ymm3, %ymm4, %ymm4     # accumulate into q[i]
    add     $32, %rax
    add     $32, %rcx
    add     $32, %r9
    sub     $4, %rdi
    jmp     .Lin4

    # ---- scalar tail loop (m % 4 remaining columns) ----
.Lintail:
    test    %rdi, %rdi
    jz      .Lqdone
    vmovsd  (%rax), %xmm0           # A[i*m+j]
    vmulpd  %xmm0, %xmm6, %xmm1     # r[i] * A
    vmovsd  (%rcx), %xmm2
    vaddpd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)           # s[j] += r[i]*A
    vmovsd  (%r9), %xmm3            # p[j]
    vmulpd  %xmm0, %xmm3, %xmm3     # A * p
    vaddpd  %xmm3, %xmm5, %xmm5     # accumulate into q[i] (lane 0)
    add     $8, %rax
    add     $8, %rcx
    add     $8, %r9
    dec     %rdi
    jmp     .Lintail

    # ---- horizontal sum of q accumulators -> q[i] ----
.Lqdone:
    vextractf128 $1, %ymm4, %xmm0   # xmm0 = lanes 2,3
    vaddpd  %xmm0, %xmm4, %xmm4     # lane0 = q0+q2, lane1 = q1+q3
    vaddpd  %xmm5, %xmm4, %xmm4     # fold in scalar tail (lane 0)
    vunpckhpd %xmm4, %xmm4, %xmm0   # xmm0[0] = xmm4[1]
    vaddsd  %xmm0, %xmm4, %xmm4     # lane0 = full sum
    vmovsd  %xmm4, (%r8)            # q[i] = result

    # advance pointers / counters
    lea     (%rdx,%r10,8), %rdx     # rdx += m*8  -> next row of A
    add     $8, %r8                 # next q element
    add     $8, %r11                # next r element
    dec     %rsi
    jnz     .Louter

    pop     %rbx
    pop     %rbp
    ret

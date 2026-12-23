# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# System V ABI on entry:
#   rdi = m
#   rsi = n
#   rdx = A (n x m, row-major)
#   rcx = s (m elements, output)
#   r8  = q (n elements, output)
#   r9  = p (m elements, input)
#   [rsp+8] = r (n elements, input)
#
# Register usage:
#   r10 = m (constant)
#   r12 = s base pointer
#   rbx = advancing r pointer
#   rdx = advancing A pointer (continuous across rows)
#   rcx = advancing s pointer (reset each row)
#   r11 = advancing p pointer (reset each row)
#   r8  = advancing q pointer
#   rsi = row counter (n)
#   ymm4 = broadcast r[i], xmm3 = scalar r[i]
#   ymm5 = q[i] vector accumulator, xmm6 = q[i] scalar tail accumulator

    .text
    .globl  bicg
    .p2align 4
bicg:
    push    %rbx
    push    %r12
    mov     24(%rsp), %rbx        # r pointer (7th argument)
    mov     %rcx, %r12            # save s base
    mov     %rdi, %r10            # save m

    # ---------------- zero s[0..m-1] ----------------
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r10, %rax
.Lzero_vec:
    cmp     $4, %rax
    jl      .Lzero_tail
    vmovupd %ymm0, (%rcx)
    add     $32, %rcx
    sub     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    test    %rax, %rax
    jz      .Lzero_done
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    dec     %rax
    jnz     .Lzero_tail
.Lzero_done:

    # ---------------- main loop over rows i ----------------
.Lrow_loop:
    vbroadcastsd (%rbx), %ymm4      # ymm4 = r[i] in all lanes
    vmovsd  (%rbx), %xmm3           # xmm3 = r[i] (scalar)
    vxorpd  %ymm5, %ymm5, %ymm5     # q vector accumulator = 0
    vxorpd  %xmm6, %xmm6, %xmm6     # q scalar tail accumulator = 0
    mov     %r9,  %r11              # p pointer back to start
    mov     %r12, %rcx              # s pointer back to start
    mov     %r10, %rax              # j counter = m

    # ---- vector loop over j (4 doubles at a time) ----
.Lj_vec:
    cmp     $4, %rax
    jl      .Lj_tail
    vmovupd (%rdx), %ymm0           # A[i*m+j .. +3]
    vmovupd (%r11), %ymm2           # p[j .. +3]
    vmulpd  %ymm0, %ymm2, %ymm2     # A * p
    vaddpd  %ymm2, %ymm5, %ymm5     # q acc += A*p
    vmulpd  %ymm4, %ymm0, %ymm1     # r[i] * A
    vmovupd (%rcx), %ymm3           # s[j .. +3]
    vaddpd  %ymm1, %ymm3, %ymm3     # s += r[i]*A
    vmovupd %ymm3, (%rcx)
    add     $32, %rdx
    add     $32, %r11
    add     $32, %rcx
    sub     $4, %rax                # rax ends as m mod 4
    jmp     .Lj_vec

    # ---- scalar tail of j ----
.Lj_tail:
    test    %rax, %rax
    jz      .Lj_end
    vmovsd  (%rdx), %xmm0           # A[i*m+j]
    vmovsd  (%rcx), %xmm1           # s[j]
    vmulsd  %xmm3, %xmm0, %xmm2     # r[i] * A
    vaddsd  %xmm2, %xmm1, %xmm1     # s[j] += r[i]*A[j]
    vmovsd  %xmm1, (%rcx)
    vmulsd  (%r11), %xmm0, %xmm7    # A[j] * p[j]
    vaddsd  %xmm7, %xmm6, %xmm6     # tail accumulator += A*p
    add     $8, %rdx
    add     $8, %r11
    add     $8, %rcx
    dec     %rax
    jnz     .Lj_tail

.Lj_end:
    # ---- horizontal sum of q accumulator + store q[i] ----
    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm5, %xmm0, %xmm0     # lanes: q0+q4, q1+q5
    vunpckhpd %xmm0, %xmm0, %xmm1   # both lanes = high qword
    vaddsd  %xmm1, %xmm0, %xmm0     # low = q0+q1+q4+q5
    vaddsd  %xmm6, %xmm0, %xmm0     # add scalar tail
    vmovsd  %xmm0, (%r8)            # q[i] = result
    add     $8, %r8
    add     $8, %rbx                # advance r pointer
    dec     %rsi
    jnz     .Lrow_loop

    vzeroupper
    pop     %r12
    pop     %rbx
    ret

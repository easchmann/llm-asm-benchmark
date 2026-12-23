    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp) at entry

bicg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r14             # m
    mov     %rsi, %r12             # n
    mov     %rdx, %rbx             # A
    mov     %rcx, %r13             # s
    mov     %r8,  %r15             # q
    mov     %r9,  %rbp             # p
    mov     64(%rsp), %r11         # r

    # ---------- Loop 1: zero s ----------
    vxorps  %ymm0, %ymm0, %ymm0
    xor     %ecx, %ecx

    # zero s vectorized if m >= 8
    cmp     $8, %r14
    jl      .Lzero_all_scalar

    mov     %r14, %rax
    shr     $3, %rax               # vector_count = m / 8
    xor     %rcx, %rcx
.Lzero_vec_loop:
    vmovupd %ymm0, (%r13,%rcx,8)
    add     $8, %rcx
    dec     %rax
    jnz     .Lzero_vec_loop

    # remainder scalar
    cmp     %rcx, %r14
    je      .Lzero_done
.Lzero_tail:
    movsd   %xmm0, (%r13,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jl      .Lzero_tail
    jmp     .Lzero_done

.Lzero_all_scalar:
    xor     %ecx, %ecx
.Lzero_scalar:
    movsd   %xmm0, (%r13,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jl      .Lzero_scalar
.Lzero_done:

    # ---------- Main outer loop ----------
    xor     %r8d, %r8d             # i = 0

.Louter_loop:
    mov     %r8, %rax
    imul    %r14, %rax             # i*m
    lea     (%rbx,%rax,8), %r10    # row = A + i*m*8

    vmovsd  (%r11,%r8,8), %xmm0    # r[i]
    vbroadcastsd %xmm0, %ymm0

    vxorps  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r8,8)    # q[i] = 0.0

    xor     %ecx, %ecx             # j = 0
    vxorps  %ymm3, %ymm3, %ymm3    # q vector accumulator

    # vectorized portion if m >= 8
    cmp     $8, %r14
    jl      .Linner_all_scalar

    mov     %r14, %rax
    and     $~7, %rax              # largest multiple of 8 ≤ m

.Linner_vec:
    cmp     %rax, %rcx
    jge     .Linner_after_vec

    vmovupd (%r10,%rcx,8), %ymm2   # A[j..j+7]
    vmovupd (%rbp,%rcx,8), %ymm4   # p[j..j+7]
    vmulpd  %ymm4, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3    # q vector accumulation

    # s[j] += r[i] * A[j]
    vmovupd (%r13,%rcx,8), %ymm6
    vmulpd  %ymm0, %ymm2, %ymm7    # r[i]*A[j]
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rcx,8)

    add     $8, %rcx
    jmp     .Linner_vec

.Linner_after_vec:
    # scalar tail for remaining elements
    cmp     %r14, %rcx
    jge     .Linner_done

.Linner_tail_scalar:
    vmovsd  (%r10,%rcx,8), %xmm2   # A[j]
    vmovsd  (%rbp,%rcx,8), %xmm4   # p[j]
    vmulsd  %xmm4, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1    # q scalar accumulation

    vmovsd  (%r13,%rcx,8), %xmm6   # s[j]
    vmulsd  %xmm0, %xmm2, %xmm7    # r[i]*A[j]
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rcx,8)

    inc     %rcx
    cmp     %r14, %rcx
    jl      .Linner_tail_scalar
    jmp     .Linner_done

.Linner_all_scalar:
    xor     %ecx, %ecx
.Linner_all_scalar_loop:
    vmovsd  (%r10,%rcx,8), %xmm2   # A[j]
    vmovsd  (%rbp,%rcx,8), %xmm4   # p[j]
    vmulsd  %xmm4, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1    # q scalar accumulation

    vmovsd  (%r13,%rcx,8), %xmm6   # s[j]
    vmulsd  %xmm0, %xmm2, %xmm7    # r[i]*A[j]
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rcx,8)

    inc     %rcx
    cmp     %r14, %rcx
    jl      .Linner_all_scalar_loop

.Linner_done:
    # combine vector and scalar q accumulators
    # First horizontal sum of ymm3
    vextractf128 $1, %ymm3, %xmm4   # upper 128 bits
    vaddpd  %xmm4, %xmm3, %xmm5     # sum of 4 values (lower)
    vshufpd $1, %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm7     # sum upper 2 lanes
    vshufpd $1, %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm7, %xmm8     # wait, this is getting complicated

# Better approach: do horizontal sum properly
    vextractf128 $1, %ymm3, %xmm4   # upper lanes
    vaddpd  %xmm4, %xmm3, %xmm3     # combine upper and lower halves
    vhaddpd %xmm3, %xmm3, %xmm3     # horizontal add within 128-bit
    vaddsd  %xmm3, %xmm1, %xmm1     # add to scalar accumulator
    vmovsd  %xmm1, (%r15,%r8,8)     # store q[i]

    inc     %r8
    cmp     %r12, %r8
    jl      .Louter_loop

    # restore registers
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

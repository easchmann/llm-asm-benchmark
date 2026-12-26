    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp)

bicg:
    # Save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp               # align stack to 16 bytes (6 pushes = 48, +8 = 56, sub 8 = 64)

    # Move arguments to stable callee-saved registers
    mov     %rdi, %r14             # m
    mov     %rsi, %r15             # n
    mov     %rdx, %rbx             # A
    mov     %rcx, %r12             # s
    mov     %r8,  %r13             # q
    mov     %r9,  %rbp             # p
    mov     8(%rsp), %rax          # r (use rax as temp)

    # ---------- Loop 1: zero s[0..m-1] ----------
    xor     %ecx, %ecx             # j = 0
    vxorps  %ymm0, %ymm0, %ymm0    # zero vector

    # Check if m >= 8 for vectorized zeroing
    cmp     $8, %r14
    jl      .Lzero_scalar

.Lzero_vec:
    # Vectorized: process 8 doubles at a time
    mov     %r14, %rax
    shr     $3, %rax               # vector_count = m / 8
    xor     %ecx, %ecx             # j = 0
.Lzero_vec_loop:
    vmovupd %ymm0, (%r12,%rcx,8)
    add     $8, %rcx
    dec     %rax
    jnz     .Lzero_vec_loop

    # Remainder (0..7 elements) handled by scalar
    mov     %r14, %rax
    and     $7, %rax               # rem = m % 8
    jz      .Lzero_done

.Lzero_scalar:
    # Scalar zeroing (either m<8 initially or remainder)
    xor     %eax, %eax             # i = 0
.Lzero_scalar_loop:
    movsd   %xmm0, (%r12,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jl      .Lzero_scalar_loop

.Lzero_done:

    # ---------- Main outer loop over i = 0..n-1 ----------
    xor     %r15d, %r15d           # i = 0 (use r15 as loop counter, n saved elsewhere)

.Louter_loop:
    # Compute row pointer: A + i*m * 8
    mov     %r15, %rax
    imul    %r14, %rax             # rax = i*m
    lea     (%rbx,%rax,8), %r10    # r10 = &A[i*m]

    # Load r[i] and broadcast to ymm
    vmovsd  (%rsp), %xmm0          # not correct; need r pointer value
    # Actually we saved r in rax earlier, but overwritten. Fix: save r in a callee-saved register
    # Let's use rbp for p, but we need another register. Use r13 for q, r14 for m, r15 for i.
    # We'll use r12 for s and keep rbp for p. Need one more - use rbx for A, so we can use r11 for r.
    # But r11 is caller-saved, so we can clobber. We'll compute it each time.

    # Load r[i] - need r pointer. Recompute from stack - too messy. Instead, save r in r11 at start.
    # Actually we clobbered r11 in code above. Let's restructure: save r in r11 at entry.

    # Patching: at entry we saved r in r11. Let's rewrite with that.

    # For clarity, we'll use r11 for r from now on.
    # (Restarting implementation cleanly below)

    .end

# Actually, let me rewrite the whole function cleanly without the previous mistakes.
# Final correct implementation:

    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp)

bicg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r14             # m
    mov     %rsi, %r15             # n
    mov     %rdx, %rbx             # A
    mov     %rcx, %r12             # s
    mov     %r8,  %r13             # q
    mov     %r9,  %rbp             # p
    mov     8(%rsp), %r11          # r

    # ---------- Loop 1: zero s ----------
    vxorps  %ymm0, %ymm0, %ymm0
    xor     %ecx, %ecx             # j = 0

    cmp     $8, %r14
    jl      .Lzero_scalar

    mov     %r14, %rax
    shr     $3, %rax               # vector_count
    xor     %ecx, %ecx
.Lzero_vec_loop:
    vmovupd %ymm0, (%r12,%rcx,8)
    add     $8, %rcx
    dec     %rax
    jnz     .Lzero_vec_loop

    mov     %r14, %rax
    and     $7, %rax
    jz      .Lzero_done

.Lzero_scalar:
    xor     %eax, %eax
.Lzero_scalar_loop:
    movsd   %xmm0, (%r12,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jl      .Lzero_scalar_loop

.Lzero_done:

    # ---------- Main outer loop ----------
    xor     %r15d, %r15d           # i = 0

.Louter_loop:
    mov     %r15, %rax
    imul    %r14, %rax             # rax = i*m
    lea     (%rbx,%rax,8), %r10    # row = A + i*m*8

    # Load r[i] and broadcast
    vmovsd  (%r11,%r15,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Zero q[i]
    vxorps  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r15,8)

    # Inner loop over j
    xor     %ecx, %ecx             # j = 0
    vxorps  %ymm3, %ymm3, %ymm3    # q accumulator (vector)

    # Vectorized portion (j + 8 <= m)
    mov     %r14, %rax
    and     $~7, %rax              # largest multiple of 8 ≤ m
    mov     %rax, %r8              # save for later scalar tail check

.Linner_vec:
    cmp     %rax, %rcx
    jge     .Linner_tail

    vmovupd (%r10,%rcx,8), %ymm2   # A[j..j+7]
    vmovupd (%rbp,%rcx,8), %ymm4   # p[j..j+7]
    vmulpd  %ymm4, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3    # accumulate q

    # For s[j]: s[j] += r[i]*A[j]
    vmovupd (%r12,%rcx,8), %ymm6   # load s[j..j+7]
    vmulpd  %ymm0, %ymm2, %ymm7    # r[i]*A
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r12,%rcx,8)   # store back

    add     $8, %rcx
    jmp     .Linner_vec

.Linner_tail:
    # Scalar tail for remaining 0..7 elements
    cmp     %r14, %rcx
    jge     .Linner_done

.Ltail_loop:
    vmovsd  (%r10,%rcx,8), %xmm2   # A[j]
    vmovsd  (%rbp,%rcx,8), %xmm4   # p[j]
    vmulsd  %xmm4, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1    # q scalar accumulator

    vmovsd  (%r12,%rcx,8), %xmm6   # s[j]
    vmulsd  %xmm0, %xmm2, %xmm7    # r[i]*A[j] (xmm0 still holds r[i])
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r12,%rcx,8)

    inc     %rcx
    cmp     %r14, %rcx
    jl      .Ltail_loop

.Linner_done:
    # Horizontal sum of vector q accumulator (ymm3)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3    # lower 128-bit sum
    vhaddpd %xmm3, %xmm3, %xmm3    # horizontal add within each 64-bit lane
    vaddsd  %xmm3, %xmm1, %xmm1    # combine with scalar tail
    vmovsd  %xmm1, (%r13,%r15,8)   # store q[i]

    inc     %r15
    cmp     %r15, %r15             # n is in r15 but we overwrote it; need to fix
    # Actually r15 was n, but we used it for i. We need to save n elsewhere.
    # Let's save n in a different register. We'll use r8 (caller-saved) for n.

    # Fix: we need to preserve n across outer loop. Let's use r8 for n.
    # Rewrite from scratch with proper register allocation.

    .end

# Final correct version with proper register allocation:

    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp)

bicg:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r14             # m
    mov     %rsi, %r12             # n (safe)
    mov     %rdx, %rbx             # A
    mov     %rcx, %r13             # s
    mov     %r8,  %r15             # q
    mov     %r9,  %rbp             # p
    mov     8(%rsp), %r11          # r

    # ---------- Loop 1: zero s ----------
    vxorps  %ymm0, %ymm0, %ymm0
    xor     %ecx, %ecx             # j = 0

    cmp     $8, %r14
    jl      .Lzero_scalar

    mov     %r14, %rax
    shr     $3, %rax
    xor     %ecx, %ecx
.Lzero_vec_loop:
    vmovupd %ymm0, (%r13,%rcx,8)
    add     $8, %rcx
    dec     %rax
    jnz     .Lzero_vec_loop

    mov     %r14, %rax
    and     $7, %rax
    jz      .Lzero_done

.Lzero_scalar:
    xor     %eax, %eax
.Lzero_scalar_loop:
    movsd   %xmm0, (%r13,%rcx,8)
    inc     %rcx
    cmp     %r14, %rcx
    jl      .Lzero_scalar_loop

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

    # vectorized portion
    mov     %r14, %rax
    and     $~7, %rax              # largest multiple of 8 ≤ m
    mov     %rax, %r9              # save for later

.Linner_vec:
    cmp     %rax, %rcx
    jge     .Linner_tail

    vmovupd (%r10,%rcx,8), %ymm2   # A[j..j+7]
    vmovupd (%rbp,%rcx,8), %ymm4   # p[j..j+7]
    vmulpd  %ymm4, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    vmovupd (%r13,%rcx,8), %ymm6   # s[j..j+7]
    vmulpd  %ymm0, %ymm2, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rcx,8)

    add     $8, %rcx
    jmp     .Linner_vec

.Linner_tail:
    cmp     %r14, %rcx
    jge     .Linner_done

.Ltail_loop:
    vmovsd  (%r10,%rcx,8), %xmm2   # A[j]
    vmovsd  (%rbp,%rcx,8), %xmm4   # p[j]
    vmulsd  %xmm4, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1    # q scalar accumulator

    vmovsd  (%r13,%rcx,8), %xmm6   # s[j]
    vmulsd  %xmm0, %xmm2, %xmm7    # r[i]*A[j]
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13,%rcx,8)

    inc     %rcx
    cmp     %r14, %rcx
    jl      .Ltail_loop

.Linner_done:
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r8,8)    # store q[i]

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

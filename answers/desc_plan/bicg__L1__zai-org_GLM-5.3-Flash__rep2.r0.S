# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# s[j] = 0 initially; per row i:
#   q[i] = sum_j A[i][j] * p[j]
#   s[j] += r[i] * A[i][j]   for all j
#
# GNU assembler, AT&T syntax, System V AMD64, AVX only (no AVX-512, no FMA).

    .text
    .globl  bicg
    .type   bicg, @function

# Register roles:
#   rbp = m (fixed)
#   r12 = n (outer loop countdown)
#   r13 = 8*m  (row stride of A in bytes)
#   r14 = s base pointer (fixed)
#   rbx = r pointer (advanced 8 bytes per row)
#   rdx = A row base pointer (advanced by r13 per row)
#   r8  = q write pointer (advanced 8 bytes per row)
#   r9  = p base pointer (fixed)
#   r15 = floor(m/4), vector chunk count per row
#   rax, rcx, rsi, r10, r11, xmm0-xmm8, ymm1-ymm8, ymm15: scratch

bicg:
    # r is the 7th argument, on the stack at 8(%rsp) at entry.
    # Capture it before any pushes change the offset.
    mov     8(%rsp), %r11
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbp              # m
    mov     %rsi, %r12              # n
    mov     %rcx, %r14              # s base
    mov     %r11, %rbx              # r pointer
    lea     0(,%rbp,8), %r13        # 8*m bytes = row stride
    mov     %rbp, %r15
    shr     $2, %r15                # floor(m/4) vector chunks

    # ---------------- zero s ----------------
    vxorpd  %ymm15, %ymm15, %ymm15
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %r14, %rcx              # working pointer
    mov     %rbp, %rax              # count = m
.Lzero_vec:
    cmp     $4, %rax
    jl      .Lzero_scal
    vmovupd %ymm15, (%rcx)
    add     $32, %rcx
    sub     $4, %rax
    jmp     .Lzero_vec
.Lzero_scal:
    test    %rax, %rax
    je      .Lzero_done
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    dec     %rax
    jmp     .Lzero_scal
.Lzero_done:

    # ---------------- outer loop over rows ----------------
.Louter:
    mov     %rdx, %rax              # A row pointer (A[i*m])
    mov     %r9, %r10               # p working pointer
    mov     %r14, %r11              # s working pointer
    vxorpd  %ymm1, %ymm1, %ymm1     # q vector accumulator
    vxorpd  %xmm2, %xmm2, %xmm2     # q scalar tail accumulator
    vmovsd  (%rbx), %xmm3           # r[i]
    vbroadcastsd %xmm3, %ymm4       # r[i] in all lanes

    # vector chunks: floor(m/4) chunks of 4 doubles
    mov     %r15, %rsi
    test    %rsi, %rsi
    je      .Ltail
.Linner_vec:
    vmovupd (%rax), %ymm5           # A[i][j..j+3]
    vmovupd (%r10), %ymm6           # p[j..j+3]
    vmulpd  %ymm6, %ymm5, %ymm7     # A*p
    vaddpd  %ymm7, %ymm1, %ymm1     # q accumulator += A*p
    vmulpd  %ymm4, %ymm5, %ymm8     # r[i]*A
    vmovupd (%r11), %ymm6           # s[j..j+3] (old)
    vaddpd  %ymm8, %ymm6, %ymm6     # s + r[i]*A
    vmovupd %ymm6, (%r11)
    add     $32, %rax
    add     $32, %r10
    add     %r13_begin_dummy: 0, %r10_dummy  # placeholder removed below
    add     $32, %r11
    dec     %rsi
    jnz     .Linner_vec

    # scalar tail: m mod 4 elements (possibly 0)
.Ltail:
    mov     %rbp, %rsi
    and     $3, %rsi
    je      .Lrow_q
.Ltail_loop:
    vmovsd  (%rax), %xmm5           # A[i][j]
    vmovsd  (%r10), %xmm6           # p[j]
    vmulsd  %xmm6, %xmm5, %xmm7     # A[i][j]*p[j]
    vaddsd  %xmm7, %xmm2, %xmm2     # q tail accumulator
    vmulsd  %xmm3, %xmm5, %xmm8     # r[i]*A[i][j]
    vmovsd  (%r11), %xmm6           # s[j] (old)
    vaddsd  %xmm8, %xmm6, %xmm6     # s[j] + r[i]*A[i][j]
    vmovsd  %xmm6, (%r11)
    add     $8, %rax
    add     $8, %r10
    add     $8, %r11
    dec     %rsi
    jnz     .Ltail_loop

    # ---------------- finish q[i] ----------------
.Lrow_q:
    vextractf128 $1, %ymm1, %xmm5   # high lanes of q accumulator
    vaddpd  %xmm5, %xmm1, %xmm5     # low + high pairs
    vhaddpd %xmm5, %xmm5, %xmm5     # full 4-way sum in both lanes
    vaddsd  %xmm2, %xmm5, %xmm5     # fold scalar tail
    vmovsd  %xmm5, (%r8)            # q[i]
    add     $8, %r8

    # ---------------- row advance ----------------
    add     %r13, %rdx              # next A row
    add     $8, %rbx                # next r element
    dec     %r12
    jnz     .Louter

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   bicg, .-bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:
#   q[i] = sum_j A[i][j] * p[j]        (0 <= i < n)
#   s[j] = sum_i A[i][j] * r[i]        (0 <= j < m)
#
# GNU assembler, AT&T syntax, System V x86-64, no AVX-512, no FMA3,
# no external calls.

.text
.globl bicg
.type  bicg, @function
bicg:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $24, %rsp                 # rsp stays 16-byte aligned

    # ---------------- register setup ----------------
    mov    %rdi, %rbx                # m  -> later scaled to 8*m
    mov    %rsi, %rbp                # n  (row loop counter, counts down)
    mov    %rdx, %r12                # A base pointer (advanced one row per iter)
    mov    %rcx, %r13                # s base pointer (fixed)
    mov    %r8,  %r15                # q pointer (advanced 8 bytes per row)
    mov    %r9,  %r14                # p base pointer (fixed)
    mov    80(%rsp), %rax            # 7th argument: r
    mov    %rax, (%rsp)              # [rsp]   = r pointer (incremented in memory)
    shl    $3, %rbx                  # rbx = 8*m
    mov    %rbx, 8(%rsp)             # [rsp+8] = stride8 = 8*m bytes per A row

    # ---------------- pass 0: zero s ----------------
    vxorpd %ymm15, %ymm15, %ymm15
    xor    %ecx, %ecx                # byte offset into s
    mov    8(%rsp), %rdx             # stride8
    cmp    $32, %rdx
    jb     .Lzero_tail
.Lzero_vec:
    vmovupd %ymm15, (%r13,%rcx)
    add    $32, %rcx
    cmp    %rdx, %rcx
    jb     .Lzero_vec
.Lzero_tail:
    vxorpd %xmm15, %xmm15, %xmm15
    cmp    %rdx, %rcx
    jae    .Lzero_done
.Lzero_scalar:
    vmovsd %xmm15, (%r13,%rcx)
    add    $8, %rcx
    cmp    %rdx, %rcx
    jb     .Lzero_scalar
.Lzero_done:

    # ---------------- outer loop over rows ----------------
.Lrow_loop:
    mov    (%rsp), %rax              # current r element
    vbroadcastsd (%rax), %ymm0        # ymm0 = r[i] in all lanes (AVX2)
    addq   $8, (%rsp)                # advance r pointer for next row

    vxorpd %ymm4, %ymm4, %ymm4        # vector dot-product accumulator
    vxorpd %xmm5, %xmm5, %xmm5        # scalar-tail dot-product accumulator
    xor    %ecx, %ecx                # in-row byte offset
    mov    8(%rsp), %rdx             # stride8

    cmp    $32, %rdx
    jb     .Ltail

    # vector body: 4 doubles per iteration at offsets 0,32,...
.Lvec:
    vmovupd (%r12,%rcx), %ymm1        # A[i][j..j+3]
    vmovupd (%r14,%rcx), %ymm2        # p[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3       # A*p
    vaddpd  %ymm3, %ymm4, %ymm4       # dot-product acc +=
    vmulpd  %ymm0, %ymm1, %ymm1       # A*r[i]
    vaddpd  (%r13,%rcx), %ymm1, %ymm1 # += s[j..j+3]
    vmovupd %ymm1, (%r13,%rcx)        # store s[j..j+3]
    add    $32, %rcx
    cmp    %rdx, %rcx
    jb     .Lvec

    # scalar tail: remaining m mod 4 elements, step 8 bytes
.Ltail:
    cmp    %rdx, %rcx
    jae    .Lreduce
.Ltail_loop:
    vmovsd (%r12,%rcx), %xmm1         # A[i][j]
    vmulsd %xmm0, %xmm1, %xmm1        # A[i][j] * r[i]
    vmovsd (%r14,%rcx), %xmm2         # p[j]
    vaddsd (%r13,%rcx), %xmm1, %xmm3  # s[j] + A*r[i]
    vmovsd %xmm3, (%r13,%rcx)         # store s[j]
    vmulsd %xmm2, %xmm1, %xmm1        # A[i][j] * r[i] * p[j]
    vaddsd %xmm1, %xmm5, %xmm5        # dot-product tail acc +=
    add    $8, %rcx
    cmp    %rdx, %rcx
    jb     .Ltail_loop

    # horizontal reduction of the vector accumulator, then store q[i]
.Lreduce:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm4, %xmm1, %xmm1       # pairs of lanes summed
    vunpckhpd %xmm1, %xmm1, %xmm2     # high double of xmm1
    vaddsd  %xmm2, %xmm1, %xmm1       # low + high
    vaddsd  %xmm5, %xmm1, %xmm1       # add tail contributions
    vmovsd  %xmm1, (%r15)             # q[i]
    add    $8, %r15                   # next q element

    lea    (%r12,%rbx), %r12          # advance A by one row (8*m bytes)
    dec    %rbp
    jne    .Lrow_loop

    add    $24, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size bicg, .-bicg
.section .note.GNU-stack,"",@progbits

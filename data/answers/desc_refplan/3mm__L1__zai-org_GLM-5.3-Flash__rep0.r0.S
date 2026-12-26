# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes E = A*B (ni x nk times nk x nj), F = C*D (nj x nm times nm x nl),
# then G = E*F (ni x nj times nj x nl).  All row-major, 8-byte doubles.
#
# GNU as / AT&T syntax, System V AMD64, AVX (no AVX-512), no calls.

    .text
    .globl mm3
    .type mm3, @function

# Shared multiply kernel macro.  On entry:
#   rbx = p (number of rows of X)      - row counter, counts down
#   rdi = r (inner dimension, k limit) - read-only in kernel
#   rcx = q (number of columns of X/Z) - read-only in kernel
#   r10 = q & -4                       - read-only in kernel
#   r9  = 8*q  (X/Z row stride)        - read-only in kernel
#   r11 = 8*r  (Y row stride)          - read-only in kernel
#   r13 = X (output matrix base)
#   r14 = Y (left operand base)
#   r12 = Z (right operand base)
# Kernel clobbers: rax, rbx, rbp, r13, r14, r15 (and ymm0-ymm2).
.macro MATMUL
.Lrow\@:
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %eax, %eax               # zero row i of X
.Lzv\@:
    cmp     %rax, %r10
    jbe     .Lzs\@
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lzv\@
.Lzs\@:
    cmp     %rax, %rcx
    jbe     .Lzdone\@
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .Lzs\@
.Lzdone\@:
    xor     %ebp, %ebp               # k = 0
    mov     %r12, %r15               # r15 = Z base
.Lkloop\@:
    cmp     %rbp, %rdi
    jle     .Lkdone\@
    vbroadcastsd (%r14,%rbp,8), %ymm0     # ymm0 = Y[i][k]
    xor     %eax, %eax
.Ljv\@:
    cmp     %rax, %r10
    jbe     .Ljs\@
    vmulpd  (%r15,%rax,8), %ymm0, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Ljv\@
.Ljs\@:
    cmp     %rax, %rcx
    jbe     .Ljdone\@
    vmulsd  (%r15,%rax,8), %xmm0, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    inc     %rax
    jmp     .Ljs\@
.Ljdone\@:
    add     %r9, %r15                # next row of Z (stride 8*q)
    inc     %rbp
    jmp     .Lkloop\@
.Lkdone\@:
    add     %r9, %r13                # next row of X (stride 8*q)
    add     %r11, %r14               # next row of Y (stride 8*r)
    dec     %rbx
    jnz     .Lrow\@
.endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp
    # spilled values:  ni at 0(%rsp), nj at 8(%rsp), nl at 16(%rsp), E at 24(%rsp)
    # stack args after prologue: A = 88, B = 96, F = 104,
    #                            C = 112, D = 120, G = 128
    mov     %rdi, (%rsp)
    mov     %rsi, 8(%rsp)
    mov     %rcx, 16(%rsp)
    mov     %r9, 24(%rsp)

    # ---- product a: E = A * B   (p = ni, r = nk, q = nj) ----
    mov     %r9, %r13                # X = E
    mov     88(%rsp), %r14           # Y = A
    mov     96(%rsp), %r12           # Z = B
    mov     %rdi, %rbx               # p = ni
    mov     %rdx, %rdi               # r = nk
    mov     %rsi, %rcx               # q = nj
    mov     %rsi, %r9
    shl     $3, %r9                  # 8*q
    mov     %rdx, %r11
    shl     $3, %r11                 # 8*r
    mov     %rsi, %r10
    and     $-4, %r10                # q & -4
    MATMUL

    # ---- product b: F = C * D   (p = nj, r = nm, q = nl) ----
    mov     8(%rsp), %rbx            # p = nj
    mov     104(%rsp), %r13          # X = F
    mov     112(%rsp), %r14          # Y = C
    mov     120(%rsp), %r12          # Z = D
    mov     %r8, %rdi                # r = nm
    mov     16(%rsp), %rcx           # q = nl
    mov     %rcx, %r9
    shl     $3, %r9                  # 8*q
    mov     %r8, %r11
    shl     $3, %r11                 # 8*r
    mov     %rcx, %r10
    and     $-4, %r10                # q & -4
    MATMUL

    # ---- product c: G = E * F   (p = ni, r = nj, q = nl) ----
    mov     (%rsp), %rbx             # p = ni
    mov     128(%rsp), %r13          # X = G
    mov     24(%rsp), %r14           # Y = E
    mov     104(%rsp), %r12          # Z = F
    mov     8(%rsp), %rdi            # r = nj
    mov     %rdi, %r11
    shl     $3, %r11                 # 8*r
    # rcx = nl, r9 = 8*nl, r10 = nl & -4 are all still valid from product b
    MATMUL

    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size mm3, .-mm3

    .text
    .p2align 4
    .globl  lu
    .type   lu, @function
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
lu:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = n
    mov     %rsi, %r13              # r13 = A
    mov     %rdx, %r14              # r14 = ipiv
    xor     %ebp, %ebp              # rbp = info = 0
    xor     %r15d, %r15d            # r15 = k = 0

    movabs  $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm7             # xmm7 = abs-value mask (low lane)

.Lkloop:
    cmp     %r12, %r15
    jge     .Ldone

    mov     %r15, %r10
    imul    %r12, %r10              # r10 = k*n
    lea     (%r13,%r10,8), %r9      # r9  = &A[k][0] (row k base)

    # ---------------- pivot search ----------------
    mov     %r15, %rbx              # p = k
    lea     (%r10,%r15), %rax       # k*n + k
    vmovsd  (%r13,%rax,8), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0     # maxval = |A[k][k]|
    lea     1(%r15), %rcx           # i = k+1
.Lsearch:
    cmp     %r12, %rcx
    jge     .Lsearch_done
    mov     %rcx, %rax
    imul    %r12, %rax
    add     %r15, %rax              # i*n + k
    vmovsd  (%r13,%rax,8), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1     # |A[i][k]|
    vucomisd %xmm0, %xmm1           # compare candidate : maxval
    jbe     .Lsearch_next           # keep smallest index on ties
    vmovapd %xmm1, %xmm0            # maxval = candidate
    mov     %rcx, %rbx              # p = i
.Lsearch_next:
    inc     %rcx
    jmp     .Lsearch
.Lsearch_done:
    mov     %rbx, (%r14,%r15,8)     # ipiv[k] = p

    # ---------------- test A[p][k] != 0 ----------------
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %r15, %rax              # p*n + k
    vmovsd  (%r13,%rax,8), %xmm2
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm2           # compare pivot : 0.0
    jp      .Lnonzero               # NaN counts as != 0
    jne     .Lnonzero
    # zero pivot: if (info == 0) info = k+1
    test    %rbp, %rbp
    jne     .Lupdate
    lea     1(%r15), %rbp
    jmp     .Lupdate

.Lnonzero:
    # ---------------- swap rows k and p ----------------
    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %r8      # r8 = &A[p][0]
    cmp     %rbx, %r15
    je      .Lswapdone
    xor     %ecx, %ecx
.Lswap:
    vmovsd  (%r9,%rcx,8), %xmm0
    vmovsd  (%r8,%rcx,8), %xmm1
    vmovsd  %xmm1, (%r9,%rcx,8)
    vmovsd  %xmm0, (%r8,%rcx,8)
    inc     %rcx
    cmp     %r12, %rcx
    jl      .Lswap
.Lswapdone:
    # ---------------- scale column below pivot ----------------
    vmovsd  (%r9,%r15,8), %xmm5     # d = A[k][k] (pivot, post-swap)
    lea     1(%r15), %rcx           # i = k+1
.Ldiv:
    cmp     %r12, %rcx
    jge     .Lupdate
    mov     %rcx, %rax
    imul    %r12, %rax
    add     %r15, %rax              # i*n + k
    vmovsd  (%r13,%rax,8), %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0     # A[i][k] / A[k][k]
    vmovsd  %xmm0, (%r13,%rax,8)
    inc     %rcx
    jmp     .Ldiv

    # ---------------- trailing submatrix update ----------------
.Lupdate:
    lea     1(%r15), %rsi           # i = k+1
.Lupd_i:
    cmp     %r12, %rsi
    jge     .Lknext
    mov     %rsi, %r8
    imul    %r12, %r8               # i*n
    lea     (%r8,%r15), %rax
    vbroadcastsd (%r13,%rax,8), %ymm2   # a_ik = A[i][k] in all lanes
    lea     (%r13,%r8,8), %r11          # r11 = &A[i][0]
    lea     1(%r15), %rdi               # j = k+1
.Lupd_jvec:
    lea     4(%rdi), %rax
    cmp     %r12, %rax
    jg      .Lupd_jscal                 # fewer than 4 columns left
    vmovupd (%r9,%rdi,8), %ymm3         # A[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3         # a_ik * A[k][j]
    vmovupd (%r11,%rdi,8), %ymm4        # A[i][j..j+3]
    vsubpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdi,8)
    add     $4, %rdi
    jmp     .Lupd_jvec
.Lupd_jscal:
    cmp     %r12, %rdi
    jge     .Lupd_inext
    vmovsd  (%r9,%rdi,8), %xmm3         # A[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r11,%rdi,8), %xmm4        # A[i][j]
    vsubsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rdi,8)
    inc     %rdi
    jmp     .Lupd_jscal
.Lupd_inext:
    inc     %rsi
    jmp     .Lupd_i

.Lknext:
    inc     %r15
    jmp     .Lkloop

.Ldone:
    mov     %rbp, %rax              # return info
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits

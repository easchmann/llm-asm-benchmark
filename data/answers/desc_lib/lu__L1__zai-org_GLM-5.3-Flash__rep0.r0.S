# long lu(long n, double *A, long *ipiv)
# LU factorization with partial pivoting, row-major, AT&T syntax, System V ABI.
# Uses only SSE2 (no calls, no AVX-512).

    .text
    .globl  lu
    .type   lu, @function
    .p2align 4
lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = n (kept), rsi = A (kept), rdx = ipiv (kept)
    mov     %rdi, %r10              # r10 = n
    shl     $3, %r10                # r10 = 8*n : row stride in bytes
    xor     %r8d, %r8d              # r8  = k (column loop index)
    xor     %r12d, %r12d            # r12 = info = 0

.kloop:
    cmp     %rdi, %r8               # k >= n ?
    jae     .kdone

    # r11 = &A[k][0]
    mov     %r8, %rax
    imul    %r10, %rax              # k * (8*n)
    lea     (%rsi,%rax), %r11

    # ---- pivot search: p = argmax_{i>=k} |A[i][k]|, smallest index wins ties
    mov     %r8, %r13               # p = k
    movsd   (%r11,%r8,8), %xmm1     # xmm1 = |A[k][k]|
    andpd   .absmask(%rip), %xmm1
    lea     1(%r8), %rcx            # i = k+1
    lea     (%r11,%r10), %rbx       # rbx = &A[k+1][0]
.ploop:
    cmp     %rdi, %rcx              # i >= n ?
    jae     .pdone
    movsd   (%rbx,%r8,8), %xmm2     # xmm2 = |A[i][k]|
    andpd   .absmask(%rip), %xmm2
    comisd  %xmm1, %xmm2            # compare |A[i][k]| vs current max
    jbe     .pnext                  # only strictly greater updates (keeps first max)
    movapd  %xmm2, %xmm1
    mov     %rcx, %r13              # p = i
.pnext:
    add     %r10, %rbx
    inc     %rcx
    jmp     .ploop
.pdone:
    mov     %r13, (%rdx,%r8,8)      # ipiv[k] = p

    # ---- test A[p][k] != 0  (NaN counts as nonzero; +-0 as zero)
    mov     %r13, %rax
    imul    %r10, %rax
    lea     (%rsi,%rax), %r14       # r14 = &A[p][0]
    movsd   (%r14,%r8,8), %xmm0
    pxor    %xmm3, %xmm3
    comisd  %xmm3, %xmm0
    jne     .nonzero                # ordered, != 0
    jp      .nonzero                # unordered (NaN) -> treated as != 0

    # ---- zero pivot path: info = k+1 only if info still 0
    test    %r12, %r12
    jnz     .update
    lea     1(%r8), %r12            # info = k + 1
    jmp     .update

.nonzero:
    # ---- swap rows k and p (all n columns)
    cmp     %r8, %r13
    je      .dstart                 # p == k, nothing to swap
    xor     %ecx, %ecx              # j = 0
.swap:
    cmp     %rdi, %rcx              # j >= n ?
    jae     .dstart
    movsd   (%r11,%rcx,8), %xmm0    # temp = A[k][j]
    movsd   (%r14,%rcx,8), %xmm1    # A[p][j]
    movsd   %xmm1, (%r11,%rcx,8)    # A[k][j] = A[p][j]
    movsd   %xmm0, (%r14,%rcx,8)    # A[p][j] = temp
    inc     %rcx
    jmp     .swap

.dstart:
    # ---- for i = k+1 .. n-1:  A[i][k] /= A[k][k]
    movsd   (%r11,%r8,8), %xmm1     # xmm1 = A[k][k] (pivot, post-swap)
    lea     (%r11,%r10), %rbx       # rbx = &A[k+1][0]
    lea     1(%r8), %rcx            # i = k+1
.dloop:
    cmp     %rdi, %rcx              # i >= n ?
    jae     .update
    movsd   (%rbx,%r8,8), %xmm0     # A[i][k]
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbx,%r8,8)
    add     %r10, %rbx
    inc     %rcx
    jmp     .dloop

.update:
    # ---- for i = k+1 .. n-1, j = k+1 .. n-1:
    #         A[i][j] -= A[i][k] * A[k][j]
    mov     %rdi, %r15
    sub     %r8, %r15
    dec     %r15                    # rows to update = n - k - 1
    jle     .kend                   # none
    lea     (%r11,%r10), %rbx       # rbx = &A[k+1][0], advanced per row
.rowloop:
    movsd   (%rbx,%r8,8), %xmm0     # m = A[i][k] (already divided, or zero-pivot raw)
    unpcklpd %xmm0, %xmm0           # xmm0 = {m, m}
    lea     8(%rbx,%r8,8), %rcx     # rcx = &A[i][k+1]
    lea     8(%r11,%r8,8), %rax     # rax = &A[k][k+1]
    mov     %rdi, %r9
    sub     %r8, %r9
    dec     %r9                     # column count = n - k - 1 (>= 1 here)
.iloop:
    cmp     $2, %r9                 # two columns available?
    jb      .itail
    movupd  (%rcx), %xmm1           # A[i][j..j+1]
    movupd  (%rax), %xmm2           # A[k][j..j+1]
    mulpd   %xmm0, %xmm2            # m * A[k][j..j+1]
    subpd   %xmm2, %xmm1            # A[i][j..j+1] -= ...
    movupd  %xmm1, (%rcx)
    add     $16, %rax
    add     $16, %rcx
    sub     $2, %r9
    jmp     .iloop
.itail:
    test    %r9, %r9                # one leftover column?
    jz      .rowdone
    movsd   (%rcx), %xmm1
    movsd   (%rax), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx)
.rowdone:
    add     %r10, %rbx              # next row
    dec     %r15
    jnz     .rowloop
.kend:
    inc     %r8                     # k++
    jmp     .kloop

.kdone:
    mov     %r12, %rax              # return info
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   lu, .-lu

    .section .rodata
    .align 16
.absmask:
    .quad 0x7fffffffffffffff         # abs-value mask for low double
    .quad 0x7fffffffffffffff         # abs-value mask for high double

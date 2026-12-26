# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
# Uses only caller-saved registers (rax, r8-r11, xmm0-xmm3).

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    test    %rdi, %rdi
    jle     .Ldone

    unpcklpd %xmm0, %xmm0          # xmm0 = (alpha, alpha)

    xor     %r8, %r8               # i = 0
.Lrow:
    cmp     %rdi, %r8              # i < m ?
    jge     .Ldone
    xor     %r9, %r9               # j = 0

# ---- vector loop: two columns per iteration ----
.Lcolv:
    lea     2(%r9), %rax
    cmp     %rsi, %rax             # j+2 > n ?  -> scalar tail
    jg      .Lcols

    mov     %r8, %r11              # r11 = i*n + j (index of B[i][j])
    imul    %rsi, %r11
    add     %r9, %r11

    movupd  (%rcx,%r11,8), %xmm1   # sum = B[i][j..j+1]

    lea     1(%r8), %r10           # k = i+1
.Lkv:
    cmp     %rdi, %r10             # k < m ?
    jge     .Lkvd
    mov     %r10, %rax             # rax = k*m + i
    imul    %rdi, %rax
    add     %r8, %rax
    movsd   (%rdx,%rax,8), %xmm2  # a = A[k][i]
    unpcklpd %xmm2, %xmm2          # broadcast a
    mov     %r10, %rax             # rax = k*n + j
    imul    %rsi, %rax
    add     %r9, %rax
    movupd  (%rcx,%rax,8), %xmm3   # b = B[k][j..j+1]
    mulpd   %xmm2, %xmm3
    addpd   %xmm3, %xmm1           # sum += a*b
    inc     %r10
    jmp     .Lkv
.Lkvd:
    mulpd   %xmm0, %xmm1           # sum *= alpha
    movupd  %xmm1, (%rcx,%r11,8)   # store B[i][j..j+1]
    add     $2, %r9
    jmp     .Lcolv

# ---- scalar tail: at most one column left ----
.Lcols:
    cmp     %rsi, %r9              # j >= n ?
    jge     .Lrowend

    mov     %r8, %r11              # r11 = i*n + j
    imul    %rsi, %r11
    add     %r9, %r11

    movsd   (%rcx,%r11,8), %xmm1   # sum = B[i][j]

    lea     1(%r8), %r10           # k = i+1
.Lks:
    cmp     %rdi, %r10
    jge     .Lksd
    mov     %r10, %rax             # A[k][i]
    imul    %rdi, %rax
    add     %r8, %rax
    movsd   (%rdx,%rax,8), %xmm2
    mov     %r10, %rax             # B[k][j]
    imul    %rsi, %rax
    add     %r9, %rax
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    inc     %r10
    jmp     .Lks
.Lksd:
    mulsd   %xmm0, %xmm1           # sum *= alpha
    movsd   %xmm1, (%rcx,%r11,8)

.Lrowend:
    inc     %r8
    jmp     .Lrow

.Ldone:
    ret

    .size  trmm, .-trmm

    .section .note.GNU-stack,"",@progbits

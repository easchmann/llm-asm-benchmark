# long lu(long n, double *A, long *ipiv)
# LU factorization with partial (row) pivoting; row-major n x n A.
# ipiv[k] = pivot row for column k. Returns info (0 unless singular pivot).
# GNU as, AT&T syntax, x86-64 Linux SysV. No calls. SSE2/AVX2 only.

    .text
    .p2align 4
    .globl  lu
    .type   lu, @function
lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12                  # r12 = n
    movq    %rsi, %r13                  # r13 = A
    movq    %rdx, %r14                  # r14 = ipiv
    xorl    %ebx, %ebx                  # info = 0
    xorl    %r15d, %r15d                # k = 0
    vpcmpeqd %xmm8, %xmm8, %xmm8        # abs mask (0x7fff.. in each 64-bit lane)
    vpsrlq  $1, %xmm8, %xmm8
    vpxor   %xmm9, %xmm9, %xmm9         # zero

.Louter:
    movq    %r15, %rax
    imulq   %r12, %rax                  # rax = k*n elements
    shlq    $3, %rax                    # rax = 8*k*n bytes
    movq    %r13, %r9
    addq    %rax, %r9                   # r9 = &A[k][0]

    vmovsd  (%r9,%r15,8), %xmm0         # A[k][k]
    vandpd  %xmm8, %xmm0, %xmm0         # |A[k][k]|
    movq    %r15, %r10                  # p = k
    leaq    (%r9,%r12,8), %rsi          # rsi = &A[k+1][0]
    leaq    1(%r15), %r11               # i = k+1
.LfindPiv:
    cmpq    %r12, %r11
    jge     .LpivDone
    vmovsd  (%rsi,%r15,8), %xmm1        # A[i][k]
    vandpd  %xmm8, %xmm1, %xmm1         # |A[i][k]|
    vcomisd %xmm0, %xmm1                # candidate (xmm1) vs max (xmm0)
    jbe     .Lskip                      # <= max: keep smaller index
    vmovapd %xmm1, %xmm0                # update max
    movq    %r11, %r10                  # p = i
.Lskip:
    incq    %r11
    movq    %r12, %rax                  # rax = n
    shlq    $3, %rax                    # 8n bytes per row
    addq    %rax, %rsi                  # rsi -> next row
    jmp     .LfindPiv

.LpivDone:
    movq    %r10, (%r14,%r15,8)         # ipiv[k] = p

    movq    %r10, %rax
    imulq   %r12, %rax                  # p*n
    shlq    $3, %rax
    movq    %r13, %r8
    addq    %rax, %r8                   # r8 = &A[p][0]

    vmovsd  (%r8,%r15,8), %xmm1         # A[p][k]
    vcomisd %xmm9, %xmm1
    jne     .Lswap                      # A[p][k] != 0

.Lzero:
    testq   %rbx, %rbx                  # if info == 0
    jne     .Lelim
    leaq    1(%r15), %rax
    movq    %rax, %rbx                  # info = k + 1
    jmp     .Lelim

.Lswap:
    cmpq    %r10, %r15                  # p == k -> no swap needed
    je      .LdivSetup
    xorl    %eax, %eax
.LswapLoop:
    vmovsd  (%r9,%rax,8), %xmm0
    vmovsd  (%r8,%rax,8), %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .LswapLoop

.LdivSetup:
    vmovsd  (%r9,%r15,8), %xmm1         # pivot = A[k][k]
    movq    %r12, %rax
    shlq    $3, %rax                    # rax = 8n
    movq    %r9, %rdi
    addq    %rax, %rdi                  # rdi = &A[k+1][0]
    leaq    1(%r15), %rcx               # i = k+1
.LdivLoop:
    cmpq    %r12, %rcx
    jge     .Lelim
    vmovsd  (%rdi,%r15,8), %xmm0        # A[i][k]
    vdivsd  %xmm1, %xmm0, %xmm2         # A[i][k] / pivot
    vmovsd  %xmm2, (%rdi,%r15,8)
    incq    %rcx
    addq    %rax, %rdi                  # next row
    jmp     .LdivLoop

.Lelim:
    movq    %r12, %rcx
    subq    %r15, %rcx
    subq    $1, %rcx                    # m = n - k - 1
    jle     .Lnext
    movq    %rcx, %r8                   # r8 = m rows remaining
    movq    %r15, %rax
    shlq    $3, %rax                    # rax = 8k
    leaq    8(%r9,%rax), %rdi           # rdi = &A[k][k+1]
    movq    %r12, %rax
    shlq    $3, %rax                    # rax = 8n
    leaq    (%r9,%rax), %rsi            # rsi = &A[k+1][0]
.LelimRow:
    # Recompute element count m = n - k - 1 fresh for THIS row.
    # (Previously rcx was reloaded from the decremented row counter,
    #  which truncated the later rows and corrupted the matrix.)
    movq    %r12, %rcx
    subq    %r15, %rcx
    subq    $1, %rcx                    # rcx = m elements
    vbroadcastsd (%rsi,%r15,8), %ymm4   # factor = A[i][k]
    leaq    8(%rsi,%r15,8), %r11        # r11 = &A[i][k+1]
    movq    %rdi, %r10                  # r10 = &A[k][k+1]
.LelimVec:
    cmpq    $4, %rcx
    jb      .LelimTail
    vmovupd (%r10), %ymm0               # A[k][j..j+3]
    vmulpd  %ymm4, %ymm0, %ymm0         # factor * A[k][j..]
    vmovupd (%r11), %ymm1               # A[i][j..j+3]
    vsubpd  %ymm0, %ymm1, %ymm1         # A[i][j..] - product
    vmovupd %ymm1, (%r11)
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .LelimVec
.LelimTail:
    testq   %rcx, %rcx
    je      .LrowDone
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r11), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jmp     .LelimTail
.LrowDone:
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %rax, %rsi                  # next row i
    decq    %r8
    jne     .LelimRow

.Lnext:
    vzeroupper
    incq    %r15                        # k++
    cmpq    %r12, %r15
    jl      .Louter

    movq    %rbx, %rax                  # return info
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.Lend_lu:
    .size lu, .Lend_lu - lu

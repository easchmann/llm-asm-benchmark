# long lu(long n, double *A, long *ipiv)
# LU factorisation with partial pivoting, in place.
# GNU assembler, AT&T syntax, System V x86-64.

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type  lu, @function
lu:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12              # r12 = n
    mov  %rsi, %r13              # r13 = A
    mov  %rdx, %r14              # r14 = ipiv
    xor  %ebx, %ebx              # rbx = result = 0
    xor  %r15d, %r15d            # r15 = k = 0

    mov  %r12, %rbp
    shl  $3, %rbp                # rbp = 8*n = row byte stride

    movapd .Labsmask(%rip), %xmm2   # absolute-value mask

.Lkloop:
    # ---- find pivot row p in [k, n-1] (first maximum wins) ----
    mov  %r15, %rax
    imul %rbp, %rax              # rax = byte offset of row k
    lea  (%r13,%rax), %r9        # r9 = &A[k][0]
    lea  (%r9,%r15,8), %r9       # r9 = &A[k][k]
    movsd (%r9), %xmm3
    movapd %xmm3, %xmm1
    andpd %xmm2, %xmm1
    movapd %xmm1, %xmm0          # xmm0 = best |value| (starts with row k)
    mov  %r15, %r11              # r11 = p = k
    lea  1(%r15), %rcx           # rcx = i = k+1
.Lscan:
    cmp  %r12, %rcx
    jge  .Lscan_end
    add  %rbp, %r9               # r9 = &A[i][k]
    movsd (%r9), %xmm3
    movapd %xmm3, %xmm1
    andpd %xmm2, %xmm1
    comisd %xmm0, %xmm1          # compare current vs best
    jbe  .Lscan_skip
    movapd %xmm1, %xmm0
    mov  %rcx, %r11              # p = i
.Lscan_skip:
    inc  %rcx
    jmp  .Lscan
.Lscan_end:
    mov  %r11, (%r14,%r15,8)     # ipiv[k] = p

    # ---- if largest entry is zero: record and carry on ----
    movq %xmm0, %rax
    test %rax, %rax
    jz   .Lzerocol

    # ---- swap rows k and p over their full length ----
    cmp  %r15, %r11
    je   .Lnoswap
    mov  %r15, %rax
    imul %rbp, %rax
    lea  (%r13,%rax), %r8        # r8 = row k
    mov  %r11, %rax
    imul %rbp, %rax
    lea  (%r13,%rax), %r9        # r9 = row p
    mov  %r12, %rcx              # rcx = n elements
.Lswapvec:
    cmp  $4, %rcx
    jl   .Lswaptail
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd %ymm1, (%r8)
    vmovupd %ymm0, (%r9)
    add  $32, %r8
    add  $32, %r9
    sub  $4, %rcx
    jmp  .Lswapvec
.Lswaptail:
    test %rcx, %rcx
    jz   .Lnoswap
    movsd (%r8), %xmm0
    movsd (%r9), %xmm1
    movsd %xmm1, (%r8)
    movsd %xmm0, (%r9)
    add  $8, %r8
    add  $8, %r9
    dec  %rcx
    jmp  .Lswaptail
.Lnoswap:

    # ---- divide column below diagonal and eliminate ----
    mov  %r15, %rax
    imul %rbp, %rax
    lea  (%r13,%rax), %rax       # rax = row k base
    movsd (%rax,%r15,8), %xmm5   # xmm5 = pivot = A[k][k]
    mov  %r12, %rdx
    sub  %r15, %rdx
    dec  %rdx                    # rdx = m = columns to the right = rows below
    jz   .Lnextk                 # nothing to do in last column
    mov  %rdx, %rdi              # rdi = rows remaining
    mov  %rax, %rsi
    add  %rbp, %rsi              # rsi = current row (starts at k+1)
.Lelim_row:
    movsd (%rsi,%r15,8), %xmm4   # xmm4 = A[i][k]
    divsd %xmm5, %xmm4           # factor = A[i][k] / pivot
    movsd %xmm4, (%rsi,%r15,8)   # store L entry
    lea  8(%rsi,%r15,8), %r11    # r11 = &rowi[k+1]
    lea  8(%rax,%r15,8), %r8     # r8 = &rowk[k+1]
    vbroadcastsd %xmm4, %ymm4
    mov  %rdx, %rcx              # rcx = m columns
.Lvec:
    cmp  $4, %rcx
    jl   .Lschtail
    vmovupd (%r11), %ymm0
    vmovupd (%r8), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    add  $32, %r11
    add  $32, %r8
    sub  $4, %rcx
    jmp  .Lvec
.Lschtail:
    test %rcx, %rcx              # guard: may have arrived with rcx = 0
    jz   .Lelim_nextrow
.Lscal:
    movsd (%r8), %xmm0
    mulsd %xmm4, %xmm0
    movsd (%r11), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r11)
    add  $8, %r8
    add  $8, %r11
    dec  %rcx
    jnz  .Lscal
.Lelim_nextrow:
    add  %rbp, %rsi              # next row
    dec  %rdi
    jnz  .Lelim_row
    # fall through
.Lnextk:
    inc  %r15
    cmp  %r12, %r15
    jl   .Lkloop

    vzeroupper
    mov  %rbx, %rax
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

.Lzerocol:
    test %rbx, %rbx              # keep only the first zero column
    jnz  .Lnextk
    lea  1(%r15), %rbx           # result = k + 1
    jmp  .Lnextk

    .size lu, .-lu

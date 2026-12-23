# cholesky.S
# long cholesky(long n, double *A)
# SysV x86-64 AT&T syntax
# A is n x n row-major, in/out. Returns 0 on success, else j+1 on failure.

    .text

# -------------------------------------------------------------------
# Macro: DOT dst, ptr1, ptr2, cnt
#   dst  : xmm register that receives sum_{t=0}^{cnt-1} ptr1[t]*ptr2[t]
#          (dst must not be xmm0, xmm1, xmm14)
#   ptr1 : base register holding pointer to first array of doubles
#   ptr2 : base register holding pointer to second array of doubles
#   cnt  : register holding the element count (not modified)
# Clobbers: r10, r11, xmm0, xmm1, xmm14 (and the ymm aliases thereof)
# -------------------------------------------------------------------
    .macro DOT dst, ptr1, ptr2, cnt
    vxorpd  \dst, \dst, \dst
    vxorpd  %ymm14, %ymm14, %ymm14
    mov     \cnt, %r10
    xor     %r11, %r11
.Ldot_loop1_\@:
    cmp     $4, %r10
    jl      .Ldot_rem_\@
    vmovupd (\ptr1,%r11,8), %ymm0
    vmovupd (\ptr2,%r11,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm14, %ymm14
    add     $4, %r11
    sub     $4, %r10
    jmp     .Ldot_loop1_\@
.Ldot_rem_\@:
    vextractf128 $1, %ymm14, %xmm0
    vaddpd  %xmm0, %xmm14, %xmm14
    vhaddpd %xmm14, %xmm14, %xmm14
    vaddsd  %xmm14, \dst, \dst
.Ldot_loop2_\@:
    cmp     $0, %r10
    je      .Ldot_done_\@
    vmovsd  (\ptr1,%r11,8), %xmm0
    vmovsd  (\ptr2,%r11,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, \dst, \dst
    inc     %r11
    dec     %r10
    jmp     .Ldot_loop2_\@
.Ldot_done_\@:
    .endm
# -------------------------------------------------------------------

    .globl cholesky
    .type cholesky,@function
cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx          # rbx = n
    mov     %rsi, %r12          # r12 = A
    lea     0(,%rbx,8), %r15    # r15 = n*8  (bytes per row)
    xor     %r13, %r13          # r13 = j = 0

.Louter:
    cmp     %rbx, %r13          # flags = j - n
    jge     .Lret_zero          # if j >= n -> done, return 0

    mov     %r13, %rax
    imul    %rbx, %rax          # rax = j*n
    lea     (%r12,%rax,8), %r8  # r8 = &A[j*n]  (row j base)

    movsd   (%r8,%r13,8), %xmm2 # xmm2 = d = A[j*n+j]

    DOT     %xmm15, %r8, %r8, %r13   # xmm15 = sum_{k<j} A[j,k]^2
    subsd   %xmm15, %xmm2            # d -= dot

    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm2        # compare d with 0.0
    jbe     .Lfail               # if !(d > 0.0) -> fail

    sqrtsd  %xmm2, %xmm2         # d = sqrt(d)
    movsd   %xmm2, (%r8,%r13,8)  # A[j*n+j] = d

    lea     1(%r13), %r14        # i = j+1
    lea     (%r8,%r15,1), %r9    # r9 = &A[i*n]  (row j+1 base)

.Linner:
    cmp     %rbx, %r14          # flags = i - n
    jge     .Lnext_j

    movsd   (%r9,%r13,8), %xmm3 # xmm3 = s = A[i*n+j]

    DOT     %xmm15, %r9, %r8, %r13   # xmm15 = sum_{k<j} A[i,k]*A[j,k]
    subsd   %xmm15, %xmm3            # s -= dot
    divsd   %xmm2, %xmm3             # s = s / d
    movsd   %xmm3, (%r9,%r13,8)      # A[i*n+j] = s

    add     %r15, %r9           # advance to next row
    inc     %r14
    jmp     .Linner

.Lnext_j:
    inc     %r13
    jmp     .Louter

.Lfail:
    lea     1(%r13), %rax
    jmp     .Lepilogue

.Lret_zero:
    xor     %rax, %rax

.Lepilogue:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cholesky, .-cholesky

    .text
    .globl lu
    .type lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
lu:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8           # n
    mov     %rsi, %r9           # A
    mov     %rdx, %r10          # ipiv

    xor     %eax, %eax          # return value, 0 = nonsingular
    xor     %r11d, %r11d        # k = 0

    lea     0(,%r8,8), %rbx     # row stride in bytes = 8*n

    vmovapd .Labsmask(%rip), %xmm15     # |x| mask

.Lk_loop:
    cmp     %r8, %r11
    jge     .Ldone

    # &A[k][0] and &A[k][k]
    mov     %r11, %rcx
    imul    %rbx, %rcx
    lea     (%r9,%rcx), %r12            # &A[k][0]
    lea     (%r12,%r11,8), %r13         # &A[k][k]

    # ---------------- find pivot: smallest i>=k maximizing |A[i][k]| ------
    mov     %r11, %r14                  # best = k
    vmovsd  (%r13), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0        # bestval = |A[k][k]|

    mov     %r11, %rcx                  # i
    mov     %r13, %r15                  # &A[i][k]
.Lpiv_loop:
    inc     %rcx
    cmp     %r8, %rcx
    jge     .Lpiv_done
    add     %rbx, %r15
    vmovsd  (%r15), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1                # strictly greater -> new best
    jbe     .Lpiv_loop
    vmovapd %xmm1, %xmm0
    mov     %rcx, %r14
    jmp     .Lpiv_loop
.Lpiv_done:

    mov     %r14, (%r10,%r11,8)         # ipiv[k] = pivot row

    # pivot zero?
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jp      .Lnonzero                   # NaN -> treat as nonzero
    jne     .Lnonzero
    test    %rax, %rax
    jnz     .Lnext_k
    lea     1(%r11), %rax               # first singular step: return k+1
    jmp     .Lnext_k

.Lnonzero:
    # ---------------- swap rows k and p (all n columns) ----------------
    cmp     %r11, %r14
    je      .Lno_swap
    mov     %r14, %rcx
    imul    %rbx, %rcx
    lea     (%r9,%rcx), %r15            # &A[p][0]
    xor     %rcx, %rcx
.Lswap_loop:
    vmovsd  (%r12,%rcx,8), %xmm2
    vmovsd  (%r15,%rcx,8), %xmm3
    vmovsd  %xmm3, (%r12,%rcx,8)
    vmovsd  %xmm2, (%r15,%rcx,8)
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lswap_loop
.Lno_swap:

    # ---------------- eliminate ----------------
    mov     %r8, %rbp
    sub     %r11, %rbp
    dec     %rbp                        # m = n-1-k trailing columns
    jle     .Lnext_k                    # nothing below/right

    vmovsd  (%r13), %xmm4               # pivot value

    mov     %r11, %rcx                  # i
    mov     %r13, %r15                  # &A[i][k]
.Li_loop:
    inc     %rcx
    cmp     %r8, %rcx
    jge     .Lnext_k
    add     %rbx, %r15

    vmovsd  (%r15), %xmm6
    vdivsd  %xmm4, %xmm6, %xmm6         # l = A[i][k] / pivot
    vmovsd  %xmm6, (%r15)

    vbroadcastsd %xmm6, %ymm7

    lea     8(%r15), %rdx               # &A[i][k+1]
    lea     8(%r13), %rsi               # &A[k][k+1]
    mov     %rbp, %rdi                  # remaining count

    cmp     $4, %rdi
    jl      .Ltail
.Lvec_loop:
    vmovupd (%rsi), %ymm8
    vmulpd  %ymm7, %ymm8, %ymm8
    vmovupd (%rdx), %ymm9
    vsubpd  %ymm8, %ymm9, %ymm9
    vmovupd %ymm9, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .Lvec_loop
.Ltail:
    test    %rdi, %rdi
    jle     .Li_loop
.Ltail_loop:
    vmovsd  (%rsi), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vmovsd  (%rdx), %xmm9
    vsubsd  %xmm8, %xmm9, %xmm9
    vmovsd  %xmm9, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop
    jmp     .Li_loop

.Lnext_k:
    inc     %r11
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size lu, .-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

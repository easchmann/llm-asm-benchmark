    .section .rodata
    .align 8
const_half:
    .double 0.5
const_tenth:
    .double 0.1

    .section .text
    .globl spark_shockdetect
    .type spark_shockdetect,@function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    mov     rbp, rsp            # remember rsp before dynamic allocation

    mov     r12, rdi            # n
    mov     r13, rsi            # q
    mov     r14, rdx            # shock
    movsd   xmm1, xmm0          # keep tiny in xmm1

    # allocate buffer for n+2 doubles (c array), 16-byte aligned
    lea     rax, [r12+2]
    shl     rax, 3
    add     rax, 15
    and     rax, -16
    sub     rsp, rax
    mov     r15, rsp            # C base: C[k] = c for cell (k-1), k = 0 .. n+1

    # ---- loop1: compute c[k] for k = 0 .. n+1 ----
    xor     rcx, rcx
    lea     r8, [r12+2]         # count = n+2
.L1:
    cmp     rcx, r8
    jge     .L1end
    mov     rax, rcx
    imul    rax, rax, 56
    movsd   xmm2, [r13+rax]        # rho
    movsd   xmm3, [r13+rax+32]     # p
    movsd   xmm4, [r13+rax+40]     # gamma
    maxsd   xmm2, xmm1              # max(rho, tiny)
    mulsd   xmm4, xmm3               # gamma*p
    divsd   xmm4, xmm2
    sqrtsd  xmm4, xmm4
    movsd   [r15+rcx*8], xmm4
    inc     rcx
    jmp     .L1
.L1end:

    # ---- loop2: compute shock[i] for i = 0 .. n-1 ----
    xor     rcx, rcx
.L2:
    cmp     rcx, r12
    jge     .L2end

    lea     r8, [rcx+1]          # k = i+1
    mov     rax, rcx
    imul    rax, rax, 56         # offset for cell i-1
    lea     rbx, [rax+56]        # offset for cell i
    lea     r9, [rbx+56]         # offset for cell i+1

    movsd   xmm2, [r13+rax+32]   # p[i-1]
    movsd   xmm3, [r13+rbx+32]   # p[i]
    movsd   xmm4, [r13+r9+32]    # p[i+1]
    movsd   xmm5, xmm2
    minsd   xmm5, xmm3
    minsd   xmm5, xmm4           # pmin

    movsd   xmm6, [r15+rcx*8]        # c[i-1]
    movsd   xmm7, [r15+r8*8]         # c[i]
    movsd   xmm8, [r15+r8*8+8]       # c[i+1]
    movsd   xmm9, xmm6
    minsd   xmm9, xmm7
    minsd   xmm9, xmm8           # cmin

    movsd   xmm10, [r13+rax+8]   # u[i-1]
    movsd   xmm11, [r13+r9+8]    # u[i+1]
    subsd   xmm11, xmm10
    mulsd   xmm11, [const_half]  # div = 0.5*(u[i+1]-u[i-1])

    movsd   xmm12, xmm4
    subsd   xmm12, xmm2
    mulsd   xmm12, [const_half]
    movq    rax, xmm12
    mov     r10, 0x7fffffffffffffff
    and     rax, r10
    movq    xmm12, rax           # grad = |0.5*(p[i+1]-p[i-1])|

    mulsd   xmm5, [const_half]   # 0.5*pmin
    mulsd   xmm9, [const_tenth]  # 0.1*cmin
    xorpd   xmm13, xmm13
    subsd   xmm13, xmm9          # -(0.1*cmin)

    comisd  xmm12, xmm5          # grad >= 0.5*pmin ?
    setae   r10b
    comisd  xmm13, xmm11         # -(0.1*cmin) >= div ?
    setae   r11b
    and     r10b, r11b
    movzx   rax, r10b
    mov     [r14+rcx*8], rax

    inc     rcx
    jmp     .L2
.L2end:

    mov     rsp, rbp
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size spark_shockdetect, .-spark_shockdetect

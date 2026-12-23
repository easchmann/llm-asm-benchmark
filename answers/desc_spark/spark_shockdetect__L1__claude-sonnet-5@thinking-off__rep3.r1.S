/* call-id: 577331 */
.text
.globl spark_shockdetect
.type spark_shockdetect,@function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r15          # r15 = n
    mov     %rsi, %r14          # r14 = q
    mov     %rdx, %r13          # r13 = shock
    movsd   %xmm0, %xmm15       # xmm15 = tiny

    mov     %rsp, %rbp          # save current rsp for exact restore later

    # Allocate space for c[] array: n+2 doubles
    lea     2(%r15), %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax          # round up to multiple of 16 for alignment
    sub     %rax, %rsp
    mov     %rsp, %r12          # r12 = base of c array, c[j] stored at r12 + 8*(j+1)

    # compute c[j] for j = -1 .. n   (store index k = j+1, k = 0 .. n+1)
    xor     %rcx, %rcx          # rcx = k, from 0 to n+1
    lea     1(%r15), %r8        # r8 = n+1 (last k value)
.Lc_loop:
    # cell index j = k - 1, q offset = 7*(j+1) = 7*k
    mov     %rcx, %rax
    imul    $7, %rax, %rax
    lea     (%r14,%rax,8), %rbx # pointer to cell data
    movsd   (%rbx), %xmm0       # rho
    movsd   32(%rbx), %xmm1     # pressure
    movsd   40(%rbx), %xmm2     # gamma

    maxsd   %xmm15, %xmm0       # xmm0 = max(rho, tiny)
    mulsd   %xmm2, %xmm1        # gamma * p
    divsd   %xmm0, %xmm1        # gamma*p / max(rho,tiny)
    sqrtsd  %xmm1, %xmm1

    movsd   %xmm1, (%r12,%rcx,8)

    inc     %rcx
    cmp     %r8, %rcx
    jle     .Lc_loop

    # main loop i = 0 .. n-1
    xor     %rcx, %rcx          # i
.Lmain_loop:
    # idx = i-1 -> qoff = 7*i
    mov     %rcx, %rax
    imul    $7, %rax, %rax
    lea     (%r14,%rax,8), %rbx    # pointer to cell i-1 data

    lea     56(%rbx), %r8          # pointer to cell i data
    lea     112(%rbx), %r9         # pointer to cell i+1 data

    movsd   32(%rbx), %xmm0        # p[i-1]
    movsd   32(%r8), %xmm1         # p[i]
    movsd   32(%r9), %xmm2         # p[i+1]

    movsd   %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3           # xmm3 = pmin

    # c[i-1] at r12+8*rcx, c[i] at r12+8*(rcx+1), c[i+1] at r12+8*(rcx+2)
    movsd   (%r12,%rcx,8), %xmm4       # c[i-1]
    lea     1(%rcx), %r10
    movsd   (%r12,%r10,8), %xmm5       # c[i]
    lea     2(%rcx), %r10
    movsd   (%r12,%r10,8), %xmm6       # c[i+1]

    movsd   %xmm4, %xmm7
    minsd   %xmm5, %xmm7
    minsd   %xmm6, %xmm7               # xmm7 = cmin

    # div = 0.5*(u[i+1]-u[i-1])  ; u is x-velocity, offset 8
    movsd   8(%r9), %xmm8
    subsd   8(%rbx), %xmm8
    mulsd   .Lhalf(%rip), %xmm8        # xmm8 = div

    # grad = fabs(0.5*(p[i+1]-p[i-1]))
    movsd   %xmm2, %xmm9
    subsd   %xmm0, %xmm9
    mulsd   .Lhalf(%rip), %xmm9
    andpd   .Labs_mask(%rip), %xmm9    # xmm9 = grad

    # cond1: grad >= 0.5*pmin
    mulsd   .Lhalf(%rip), %xmm3        # xmm3 = 0.5*pmin
    comisd  %xmm3, %xmm9               # grad(xmm9) >= 0.5*pmin(xmm3)
    setae   %al
    movzbl  %al, %r11d

    # cond2: -(0.1*cmin) >= div
    mulsd   .Ltenth(%rip), %xmm7       # xmm7 = 0.1*cmin
    xorpd   .Lsign_mask(%rip), %xmm7   # xmm7 = -(0.1*cmin)
    comisd  %xmm8, %xmm7               # xmm7 >= div(xmm8)
    setae   %dl
    movzbl  %dl, %edx

    and     %edx, %r11d

    mov     %r11, (%r13,%rcx,8)

    inc     %rcx
    cmp     %r15, %rcx
    jl      .Lmain_loop

    mov     %rbp, %rsp          # restore stack pointer exactly

    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.Lhalf:
    .quad 0x3FE0000000000000   # 0.5
    .quad 0
.Ltenth:
    .quad 0x3FB999999999999A   # 0.1
    .quad 0
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lsign_mask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000

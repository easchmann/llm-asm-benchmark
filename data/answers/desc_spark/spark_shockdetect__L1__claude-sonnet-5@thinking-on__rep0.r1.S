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
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp            # remember rsp before dynamic allocation

    mov     %rdi, %r12            # n
    mov     %rsi, %r13            # q
    mov     %rdx, %r14            # shock
    movapd  %xmm0, %xmm1          # keep tiny in xmm1

    # allocate buffer for n+2 doubles (c array), 16-byte aligned
    lea     2(%r12), %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r15            # C base: C[k] = c for cell (k-1), k = 0 .. n+1

    # ---- loop1: compute c[k] for k = 0 .. n+1 ----
    xor     %rcx, %rcx
    lea     2(%r12), %r8         # count = n+2
.L1:
    cmp     %r8, %rcx
    jge     .L1end
    mov     %rcx, %rax
    imul    $56, %rax, %rax
    movsd   (%r13,%rax), %xmm2        # rho
    movsd   32(%r13,%rax), %xmm3      # p
    movsd   40(%r13,%rax), %xmm4      # gamma
    maxsd   %xmm1, %xmm2              # max(rho, tiny)
    mulsd   %xmm3, %xmm4              # gamma*p
    divsd   %xmm2, %xmm4
    sqrtsd  %xmm4, %xmm4
    movsd   %xmm4, (%r15,%rcx,8)
    inc     %rcx
    jmp     .L1
.L1end:

    # ---- loop2: compute shock[i] for i = 0 .. n-1 ----
    xor     %rcx, %rcx
.L2:
    cmp     %r12, %rcx
    jge     .L2end

    lea     1(%rcx), %r8          # k = i+1
    mov     %rcx, %rax
    imul    $56, %rax, %rax       # offset for cell i-1
    lea     56(%rax), %rbx        # offset for cell i
    lea     56(%rbx), %r9         # offset for cell i+1

    movsd   32(%r13,%rax), %xmm2  # p[i-1]
    movsd   32(%r13,%rbx), %xmm3  # p[i]
    movsd   32(%r13,%r9), %xmm4   # p[i+1]
    movapd  %xmm2, %xmm5
    minsd   %xmm3, %xmm5
    minsd   %xmm4, %xmm5          # pmin

    movsd   (%r15,%rcx,8), %xmm6      # c[i-1]
    movsd   (%r15,%r8,8), %xmm7       # c[i]
    movsd   8(%r15,%r8,8), %xmm8      # c[i+1]
    movapd  %xmm6, %xmm9
    minsd   %xmm7, %xmm9
    minsd   %xmm8, %xmm9          # cmin

    movsd   8(%r13,%rax), %xmm10  # u[i-1]
    movsd   8(%r13,%r9), %xmm11   # u[i+1]
    subsd   %xmm10, %xmm11
    mulsd   const_half(%rip), %xmm11   # div = 0.5*(u[i+1]-u[i-1])

    movapd  %xmm4, %xmm12
    subsd   %xmm2, %xmm12
    mulsd   const_half(%rip), %xmm12
    movq    %xmm12, %rax
    mov     $0x7fffffffffffffff, %r10
    and     %r10, %rax
    movq    %rax, %xmm12          # grad = |0.5*(p[i+1]-p[i-1])|

    mulsd   const_half(%rip), %xmm5    # 0.5*pmin
    mulsd   const_tenth(%rip), %xmm9   # 0.1*cmin
    xorpd   %xmm13, %xmm13
    subsd   %xmm9, %xmm13          # -(0.1*cmin)

    comisd  %xmm5, %xmm12          # grad >= 0.5*pmin ?
    setae   %r10b
    comisd  %xmm11, %xmm13         # -(0.1*cmin) >= div ?
    setae   %r11b
    and     %r11b, %r10b
    movzbq  %r10b, %rax
    mov     %rax, (%r14,%rcx,8)

    inc     %rcx
    jmp     .L2
.L2end:

    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_shockdetect, .-spark_shockdetect

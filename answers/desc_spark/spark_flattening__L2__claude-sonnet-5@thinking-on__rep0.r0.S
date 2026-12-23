# spark_flattening: compute flattening coefficients
# void spark_flattening(long n, const double *q, double *flat)

.section .rodata
.align 16
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
eta_c:
    .double 1e-99
c085_c:
    .double 0.85
c075_c:
    .double 0.75
ten_c:
    .double 10.0
two_c:
    .double 2.0
one_c:
    .double 1.0
zero_c:
    .double 0.0

.section .text
.globl spark_flattening
.type spark_flattening,@function
spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx        # rbx = n
    mov %rsi, %r12        # r12 = q
    mov %rdx, %r13        # r13 = flat

    # allocate local buffer of (n+2) doubles on the stack, 16-byte aligned
    lea 2(%rbx), %rax
    shl $3, %rax
    add $15, %rax
    and $-16, %rax
    mov %rax, %r15        # r15 = allocated size (to restore later)
    sub %rax, %rsp
    mov %rsp, %r14        # r14 = base of buffer, buf[k] = f_{k-1}

    lea 2(%rbx), %r10     # limit = n+2
    xor %r8, %r8          # k = 0

.Lloop1:
    cmp %r10, %r8
    jge .Lloop1_end

    mov %r8, %r9
    imul $56, %r9
    add %r12, %r9          # r9 = P = q + 56*k  (cell j-2 base, j = k-1)

    movsd 32(%r9), %xmm0   # pm2 = p_{j-2}
    movsd 88(%r9), %xmm1   # pm1 = p_{j-1}
    movsd 144(%r9), %xmm2  # p0  = p_j
    movsd 200(%r9), %xmm3  # pp1 = p_{j+1}
    movsd 256(%r9), %xmm4  # pp2 = p_{j+2}
    movsd 64(%r9), %xmm5   # um1 = u_{j-1}
    movsd 176(%r9), %xmm6  # up1 = u_{j+1}
    movsd 152(%r9), %xmm7  # gam0 = gamma_j

    movapd %xmm3, %xmm8
    subsd %xmm1, %xmm8
    andpd absmask(%rip), %xmm8    # deltap = |pp1 - pm1|

    movapd %xmm4, %xmm9
    subsd %xmm0, %xmm9
    andpd absmask(%rip), %xmm9    # tmp = |pp2 - pm2|

    movsd eta_c(%rip), %xmm10
    maxsd %xmm9, %xmm10           # denom = max(eta, tmp)

    movapd %xmm8, %xmm11
    divsd %xmm10, %xmm11          # b = deltap / denom

    mulsd %xmm2, %xmm7            # xmm7 = gamma*p0
    movapd %xmm8, %xmm12
    divsd %xmm7, %xmm12           # Z = deltap / (gamma*p0)

    movsd c085_c(%rip), %xmm13
    subsd %xmm11, %xmm13
    mulsd ten_c(%rip), %xmm13
    maxsd zero_c(%rip), %xmm13
    minsd one_c(%rip), %xmm13      # a = clamp((0.85-b)*10,0,1)

    movsd c075_c(%rip), %xmm14
    subsd %xmm12, %xmm14
    mulsd two_c(%rip), %xmm14
    maxsd zero_c(%rip), %xmm14
    minsd one_c(%rip), %xmm14      # t = clamp((0.75-Z)*2,0,1)

    maxsd %xmm14, %xmm13           # f2 = max(a,t)

    movapd %xmm6, %xmm15
    cmpltsd %xmm5, %xmm15          # mask = (up1 < um1) ? -1 : 0

    movsd one_c(%rip), %xmm9
    andpd %xmm15, %xmm13           # f2 & mask
    andnpd %xmm9, %xmm15           # (~mask) & 1.0
    orpd %xmm15, %xmm13            # f = mask ? f2 : 1.0

    movsd %xmm13, (%r14,%r8,8)

    inc %r8
    jmp .Lloop1
.Lloop1_end:

    xor %rcx, %rcx
.Lloop2:
    cmp %rbx, %rcx
    jge .Lloop2_end

    movsd (%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    minsd %xmm1, %xmm0
    movsd 16(%r14,%rcx,8), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%rcx,8)

    inc %rcx
    jmp .Lloop2
.Lloop2_end:

    add %r15, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size spark_flattening, .-spark_flattening

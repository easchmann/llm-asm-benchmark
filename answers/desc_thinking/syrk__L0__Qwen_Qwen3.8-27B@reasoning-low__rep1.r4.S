.text
.globl syrk
.type syrk, @function
.size syrk, .-syrk

syrk:
    # void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    # rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A

    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    subq   $32, %rsp

    mov    %rdi, %r12         # n
    mov    %rsi, %r13         # m
    mov    %rdx, %r14         # C
    mov    %rcx, %r15         # A
    movsd  %xmm0, %xmm4       # alpha
    vbroadcastsd %xmm1, %ymm5 # beta broadcast to all 4 lanes

    xor    %r8d, %r8d         # i = 0

.Louter:
    # r8 = i
    # r10 = &C[i*n]
    mov    %r8, %rax
    imul   %r12, %rax
    shl    $3, %rax
    lea    (%r14, %rax), %r10

    # r11 = &A[i*m]
    mov    %r8, %rax
    imul   %r13, %rax
    shl    $3, %rax
    lea    (%r15, %rax), %r11

    # --- Scale C[i][0..i] by beta ---
    movq   %r8, %rcx
    incq   %rcx               # rcx = i+1 elements
    movq   %r10, %rax

.Lscale_vec:
    cmpq   $8, %rcx
    jb     .Lscale_tail
    vmovupd (%rax), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $64, %rax
    subq    $8, %rcx
    cmpq    $8, %rcx
    jae     .Lscale_vec
.Lscale_tail:
    testq  %rcx, %rcx
    jz     .Lscale_done
.Lscale_tail_loop:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscale_tail_loop
.Lscale_done:

    # --- For each j from 0 to i: C[i*n+j] += alpha * dot(A[i], A[j]) ---
    xor    %r9d, %r9d         # j = 0
    movq   %r15, %rbx         # rbx = &A[0] (row j=0)

.Lj_loop:
    # r9 = j, r11 = &A[i*m], rbx = &A[j*m]

    # Compute dot product: sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k]
    vxorpd %ymm2, %ymm2, %ymm2
    xorq   %rax, %rax         # k = 0 (element index)

.Lk_vec:
    leaq   (%rax, 8), %rdx
    cmpq   %r13, %rdx
    ja     .Lk_tail
    vmovupd (%r11, %rax, 8), %ymm3
    vmulpd  (%rbx, %rax, 8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $8, %rax
    jmp     .Lk_vec
.Lk_tail:
    vxorpd %xmm7, %xmm7, %xmm7
    cmpq   %r13, %rax
    jae    .Lk_done
.Lk_tail_loop:
    vmovsd  (%r11, %rax, 8), %xmm3
    vmulsd  (%rbx, %rax, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7
    addq    $8, %rax
    cmpq    %r13, %rax
    jb      .Lk_tail_loop
.Lk_done:
    # Add tail sum (in xmm7 low 64) to main 256-bit accumulator
    vmovdqu %xmm7, %xmm3      # ymm3 = [tail, 0, 0, 0, 0, 0, 0, 0]
    vaddpd  %ymm3, %ymm2, %ymm2

    # Horizontal sum of ymm2 -> scalar
    vextractf128 $1, %ymm2, %xmm0     # xmm0 = [d4,d5,d6,d7]
    vaddpd %xmm0, %xmm2, %xmm0        # xmm0 = [d0+d4, d1+d5, d2+d6, d3+d7]
    movdqu %xmm0, (%rsp)              # store 4 doubles to stack
    vaddsd 8(%rsp), %xmm0, %xmm0     # += d1+d5
    vaddsd 16(%rsp), %xmm0, %xmm0    # += d2+d6
    vaddsd 24(%rsp), %xmm0, %xmm0    # += d3+d7 => full sum

    # C[i*n + j] += alpha * dot
    vmulsd %xmm4, %xmm0, %xmm0
    vaddsd (%r10, %r9, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%r10, %r9, 8)

    # Advance j
    incq   %r9
    leaq   (%rbx, %r13, 8), %rbx     # next row of A
    cmpq   %r8, %r9
    jle    .Lj_loop

    # Advance i
    incq   %r8
    cmpq   %r12, %r8
    jb     .Louter

    vzeroupper
    addq   $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

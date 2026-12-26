# syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C: n x n row-major, A: n x m row-major, only j <= i of C updated.
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
# GNU as, AT&T syntax, System V ABI.

    .text
    .globl syrk
    .p2align 4
syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    sub     $8, %rsp            # keep stack aligned

    vmovsd  %xmm0, %xmm15       # alpha (kept live, no calls are made)
    vmovsd  %xmm1, %xmm14       # beta
    vbroadcastsd %xmm14, %ymm13 # broadcast beta to all lanes of ymm

    mov     %rdi, %rbx          # n
    mov     %rsi, %rbp          # m
    mov     %rdx, %r12          # C
    mov     %rcx, %r13          # A
    mov     %r12, %r8           # r8 = &C[i][0] (row pointer)
    mov     %r13, %r9           # r9 = &A[i][0] (row pointer)
    xor     %r14d, %r14d        # i = 0

.Li:
    # ---- scale row i, columns 0..i, by beta  (i+1 elements) ----
    lea     1(%r14), %rax       # count = i+1
    mov     %r8, %rdi
.Lscale4:
    cmp     $4, %rax
    jb      .LscaleTail
    vmovupd (%rdi), %ymm0       # unaligned load, then aligned-op-free mul
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    sub     $4, %rax
    jmp     .Lscale4
.LscaleTail:
    test    %rax, %rax
    je      .LscaleDone
.LscaleT:
    vmulsd  (%rdi), %xmm14, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rax
    jne     .LscaleT
.LscaleDone:

    # ---- for j = 0..i: C[i][j] = beta*C[i][j] + alpha*dot(A_i, A_j) ----
    mov     %r13, %r10          # r10 = &A[j][0]
    mov     %r8,  %r11          # r11 = &C[i][j]
    xor     %ecx, %ecx          # j = 0
.Lj:
    vxorpd  %ymm2, %ymm2, %ymm2 # vector accumulator (4 lanes)
    vxorpd  %xmm4, %xmm4, %xmm4 # scalar accumulator for tail
    mov     %r9,  %rdi          # rdi = &A[i][k]
    mov     %r10, %rsi          # rsi = &A[j][k]
    mov     %rbp, %rax          # k = m
.Lk4:
    cmp     $4, %rax
    jb      .LkTail
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add     $32, %rdi
    add     $32, %rsi
    sub     $4, %rax
    jmp     .Lk4
.LkTail:
    test    %rax, %rax
    je      .LkDone
.LkT:
    vmovsd  (%rdi), %xmm0
    vmulsd  (%rsi), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    add     $8, %rdi
    add     $8, %rsi
    dec     %rax
    jne     .LkT
.LkDone:
    # horizontal reduction of ymm2 + tail
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm1    # lanes: (a0+a2, a1+a3)
    vunpckhpd %xmm1, %xmm1, %xmm3  # both lanes = a1+a3
    vaddsd  %xmm3, %xmm1, %xmm1    # low lane = sum of 4
    vaddsd  %xmm4, %xmm1, %xmm1    # add tail sum
    vmulsd  %xmm15, %xmm1, %xmm1   # * alpha
    vmulsd  (%r11), %xmm14, %xmm0  # beta * C[i][j]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)
    add     $8, %r11
    lea     (%r10, %rbp, 8), %r10  # A row j += m
    inc     %rcx
    cmp     %r14, %rcx
    jbe     .Lj                    # while j <= i (lower triangle incl. diagonal)

    lea     (%r8, %rbx, 8), %r8    # C row i += n
    lea     (%r9, %rbp, 8), %r9    # A row i += m
    inc     %r14
    cmp     %rbx, %r14
    jb      .Li

    vzeroupper
    add     $8, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

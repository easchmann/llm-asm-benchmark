    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Row i of B is updated using rows k = i+1 .. m-1 of B (which have not yet
# been modified), then scaled by alpha.  The inner loop is vectorized over
# columns j with AVX2 (4 doubles per ymm).  The column tail (n mod 4) is
# handled with AVX masked loads/stores, so no out-of-bounds accesses occur.

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm15        # alpha in all 4 lanes

    movq    %rdi, %r12
    shlq    $3, %r12                  # r12 = m*8 = A row stride (bytes)
    movq    %rsi, %r13
    shlq    $3, %r13                  # r13 = n*8 = B row stride (bytes)

    xorl    %r8d, %r8d                # i = 0
    movq    %rcx, %r10                # r10 = &B[i*n]         (B row i)
    leaq    (%rdx,%r12), %rbx         # rbx = &A[(i+1)*m + i]
    movq    %rdi, %r15
    decq    %r15                      # r15 = m - i - 1       (# of k steps)

.Li_loop:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorl    %r14d, %r14d              # r14 = j byte offset = 0

# ---------------- 16 columns per iteration ----------------
.Lblk16:
    leaq    128(%r14), %rax
    cmpq    %r13, %rax
    jg      .Lblk16_done              # fewer than 16 doubles remain
    vmovupd 0(%r10,%r14), %ymm0       # acc = B[i][j .. j+15]
    vmovupd 32(%r10,%r14), %ymm1
    vmovupd 64(%r10,%r14), %ymm2
    vmovupd 96(%r10,%r14), %ymm3
    movq    %rbx, %rax                # &A[k*m + i], k = i+1
    leaq    (%r10,%r13), %r11         # &B[k*n],     k = i+1
    movq    %r15, %r9
    testq   %r9, %r9
    jle     .Lblk16_scale
.Lblk16_k:
    vbroadcastsd (%rax), %ymm4        # A[k][i]
    vmulpd  0(%r11,%r14), %ymm4, %ymm5
    vmulpd  32(%r11,%r14), %ymm4, %ymm6
    vmulpd  64(%r11,%r14), %ymm4, %ymm7
    vmulpd  96(%r11,%r14), %ymm4, %ymm8
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    addq    %r12, %rax                # next row of A
    addq    %r13, %r11                # next row of B
    decq    %r9
    jnz     .Lblk16_k
.Lblk16_scale:
    vmulpd  %ymm15, %ymm0, %ymm0      # alpha * acc
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, 0(%r10,%r14)
    vmovupd %ymm1, 32(%r10,%r14)
    vmovupd %ymm2, 64(%r10,%r14)
    vmovupd %ymm3, 96(%r10,%r14)
    addq    $128, %r14
    jmp     .Lblk16
.Lblk16_done:

# ---------------- 4 columns per iteration ----------------
.Lblk4:
    leaq    32(%r14), %rax
    cmpq    %r13, %rax
    jg      .Lblk4_done               # fewer than 4 doubles remain
    vmovupd (%r10,%r14), %ymm0
    movq    %rbx, %rax
    leaq    (%r10,%r13), %r11
    movq    %r15, %r9
    testq   %r9, %r9
    jle     .Lblk4_scale
.Lblk4_k:
    vbroadcastsd (%rax), %ymm1
    vmulpd  (%r11,%r14), %ymm1, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r12, %rax
    addq    %r13, %r11
    decq    %r9
    jnz     .Lblk4_k
.Lblk4_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%r14)
    addq    $32, %r14
    jmp     .Lblk4
.Lblk4_done:

# ---------------- masked tail: 1..3 columns ----------------
    cmpq    %r14, %r13
    jle     .Ltail_done               # no remainder

    movq    %r13, %rax
    subq    %r14, %rax                # remaining bytes: 8, 16 or 24
    leaq    mask_table(%rip), %r11
    addq    $32, %r11
    subq    %rax, %r11                # mask with low (rem/8) lanes set
    vmovdqu (%r11), %ymm14

    vmaskmovpd (%r10,%r14), %ymm14, %ymm0   # acc = B[i][tail], zeroed lanes
    movq    %rbx, %rax
    leaq    (%r10,%r13), %r11
    movq    %r15, %r9
    testq   %r9, %r9
    jle     .Ltail_scale
.Ltail_k:
    vbroadcastsd (%rax), %ymm1
    vmaskmovpd (%r11,%r14), %ymm14, %ymm2   # no faults on masked lanes
    vmulpd  %ymm2, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r12, %rax
    addq    %r13, %r11
    decq    %r9
    jnz     .Ltail_k
.Ltail_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmaskmovpd %ymm0, %ymm14, (%r10,%r14)
.Ltail_done:

    incq    %r8
    addq    %r13, %r10                # B row i+1
    leaq    8(%rbx,%r12), %rbx        # A[(i+2)*m + (i+1)]
    decq    %r15
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size trmm, .-trmm

    .section .rodata
    .align 32
mask_table:
    .quad -1, -1, -1, -1, 0, 0, 0, 0

    .section .note.GNU-stack,"",@progbits

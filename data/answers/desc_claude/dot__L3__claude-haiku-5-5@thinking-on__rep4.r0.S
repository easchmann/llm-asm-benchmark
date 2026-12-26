/* double dot(long n, const double *x, const double *y)
 * SysV AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 * Uses AVX (VEX-encoded) only. Unaligned loads are used, so no alignment is required.
 */

    .text
    .globl dot
    .type  dot, @function

dot:
    vxorpd  %ymm0, %ymm0, %ymm0        # acc0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1        # acc1 = 0
    xorl    %eax, %eax                 # i = 0
    movq    %rdi, %r8
    andq    $-8, %r8                   # r8 = n rounded down to multiple of 8

.Lloop8:                               # process 8 elements per iteration
    cmpq    %r8, %rax
    jae     .Lrem4
    vmovupd     (%rsi,%rax,8), %ymm2
    vmovupd   32(%rsi,%rax,8), %ymm3
    vmulpd      (%rdx,%rax,8), %ymm2, %ymm2
    vmulpd    32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    jmp     .Lloop8

.Lrem4:                                # at most one block of 4 remains
    movq    %rdi, %r9
    subq    %rax, %r9                  # r9 = remaining elements
    cmpq    $4, %r9
    jb      .Lreduce
    vmovupd     (%rsi,%rax,8), %ymm2
    vmulpd      (%rdx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax

.Lreduce:                              # combine vector accumulators into xmm0 (low lane)
    vaddpd          %ymm1, %ymm0, %ymm0
    vextractf128    $1, %ymm0, %xmm1
    vaddpd          %xmm1, %xmm0, %xmm0
    vunpckhpd       %xmm0, %xmm0, %xmm1
    vaddsd          %xmm1, %xmm0, %xmm0   # xmm0 = partial sum

.Lscalar:                              # 0..3 leftover elements
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd      (%rsi,%rax,8), %xmm2
    vmulsd      (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits

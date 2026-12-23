/* fft(long n, const double *tw, const double *x, double *y)
 *
 *   rdi = n, rsi = tw, rdx = x, rcx = y   (System V ABI)
 *
 * Complex numbers are stored interleaved (real, imag), so one complex
 * value occupies 16 bytes.
 *
 * Register use:
 *   r12 = n        r13 = tw      r14 = x (later 32*step)   r15 = y
 *   r8  = len      r9  = half    r10 = step = n/len         rbx = 16*step
 *   rsi = s        rdi = j       rdx = 16*j*step            r11 = y + 16*s
 *   rax, rcx, rbp = scratch
 */
    .text
    .p2align 4
    .globl  fft
    .type   fft, @function
fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # tw
    movq    %rdx, %r14              # x
    movq    %rcx, %r15              # y

    /* ---------------- bit-reversal permutation ---------------- */
    /* y[rev(i)] = x[i]; r is the bit-reversed index, maintained  */
    /* incrementally (O(1) amortized per step).                   */
    xorl    %ebp, %ebp              # i = 0
    xorl    %eax, %eax              # r = 0
.Lperm:
    movq    %rbp, %rdx
    shlq    $4, %rdx
    addq    %r14, %rdx              # &x[2*i]
    movq    %rax, %rcx
    shlq    $4, %rcx
    addq    %r15, %rcx              # &y[2*r]
    vmovups (%rdx), %xmm0
    vmovups %xmm0, (%rcx)           # copy one complex number
    incq    %rbp
    cmpq    %r12, %rbp
    jae     .Lperm_done
    movq    %r12, %rdx
    shrq    $1, %rdx                # k = n >> 1
.Lrevinc:
    testq   %rdx, %rax
    jz      .Lrevflip
    xorq    %rdx, %rax              # clear the set bit
    shrq    $1, %rdx
    jmp     .Lrevinc
.Lrevflip:
    orq     %rdx, %rax              # set the first zero bit
    jmp     .Lperm
.Lperm_done:

    /* ------------------------- butterflies -------------------- */
    movq    $2, %r8                 # len = 2
    movq    %r12, %r10
    shrq    $1, %r10                # step = n / 2
.Llen:
    cmpq    %r12, %r8
    ja      .Ldone                  # finished when len > n
    movq    %r8, %r9
    shrq    $1, %r9                 # half = len / 2
    movq    %r10, %rbx
    shlq    $4, %rbx                # 16*step  (twiddle stride, bytes)
    movq    %r10, %r14
    shlq    $5, %r14                # 32*step  (pair stride, bytes)
    xorl    %esi, %esi              # s = 0
.Ls:
    cmpq    %r12, %rsi
    jae     .Ls_done
    movq    %rsi, %rax
    shlq    $4, %rax
    leaq    (%r15,%rax), %r11       # group base = y + 16*s
    xorl    %edi, %edi              # j = 0
    xorl    %edx, %edx              # twiddle byte offset = 16*j*step

    /* ------- two butterflies per iteration (j, j+1) -------- */
.Lj2:
    leaq    2(%rdi), %rax
    cmpq    %r9, %rax
    ja      .Lj2_done               # fewer than 2 j's left
    movq    %rdi, %rax
    shlq    $4, %rax
    leaq    (%r11,%rax), %rcx       # pa = y + 16*(s+j)
    movq    %r9, %rbp
    shlq    $4, %rbp                # pb offset = 16*half
    leaq    (%rdx,%rbx), %rax       # twiddle offset for j+1
    vmovupd (%r13,%rdx), %xmm4
    vinsertf128 $1, (%r13,%rax), %ymm4, %ymm4 # [wr0,wi0,wr1,wi1]
    vmovupd (%rcx,%rbp), %ymm2                # [br0,bi0,br1,bi1]
    vpermilpd $0,  %ymm2, %ymm5               # [br0,br0,br1,br1]
    vpermilpd $15, %ymm2, %ymm6               # [bi0,bi0,bi1,bi1]
    vpermilpd $5,  %ymm4, %ymm7               # [wi0,wr0,wi1,wr1]
    vmulpd  %ymm4, %ymm5, %ymm3               # [br*wr, br*wi]
    vmulpd  %ymm7, %ymm6, %ymm8               # [bi*wi, bi*wr]
    vaddsubpd %ymm8, %ymm3, %ymm3             # [tr, ti] for both
    vmovupd (%rcx), %ymm0                     # [ar0,ai0,ar1,ai1]
    vaddpd  %ymm3, %ymm0, %ymm1               # a + t
    vsubpd  %ymm3, %ymm0, %ymm2               # a - t
    vmovupd %ymm1, (%rcx)
    vmovupd %ymm2, (%rcx,%rbp)
    addq    $2, %rdi
    addq    %r14, %rdx
    jmp     .Lj2
.Lj2_done:

    /* ----- scalar remainder (only when half == 1) ----- */
.Lj1:
    cmpq    %r9, %rdi
    jae     .Lj_done
    movq    %rdi, %rax
    shlq    $4, %rax
    leaq    (%r11,%rax), %rcx       # pa
    movq    %r9, %rbp
    shlq    $4, %rbp                # pb offset = 16*half
    vmovsd  (%rcx), %xmm0           # ar
    vmovsd  8(%rcx), %xmm1          # ai
    vmovsd  (%rcx,%rbp), %xmm2      # br
    vmovsd  8(%rcx,%rbp), %xmm3     # bi
    vmovsd  (%r13,%rdx), %xmm4      # wr
    vmovsd  8(%r13,%rdx), %xmm5     # wi
    vmovapd %xmm4, %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6     # wr*br
    vmovapd %xmm5, %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7     # wi*bi
    vsubsd  %xmm7, %xmm6, %xmm6     # tr = wr*br - wi*bi
    vmovapd %xmm4, %xmm7
    vmulsd  %xmm3, %xmm7, %xmm7     # wr*bi
    vmulsd  %xmm2, %xmm5, %xmm5     # wi*br
    vaddsd  %xmm5, %xmm7, %xmm7     # ti = wr*bi + wi*br
    vmovapd %xmm0, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4     # ar + tr
    vmovapd %xmm1, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5     # ai + ti
    vsubsd  %xmm6, %xmm0, %xmm0     # ar - tr
    vsubsd  %xmm7, %xmm1, %xmm1     # ai - ti
    vmovsd  %xmm4, (%rcx)           # a[0]
    vmovsd  %xmm5, 8(%rcx)          # a[1]
    vmovsd  %xmm0, (%rcx,%rbp)      # b[0]
    vmovsd  %xmm1, 8(%rcx,%rbp)     # b[1]
    incq    %rdi
    addq    %rbx, %rdx
    jmp     .Lj1
.Lj_done:
    addq    %r8, %rsi               # s += len
    jmp     .Ls
.Ls_done:
    addq    %r8, %r8                # len *= 2
    shrq    $1, %r10                # step /= 2
    jmp     .Llen
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits

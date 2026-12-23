    .text
    .globl fft
    .type   fft, @function

# void fft(long n (rdi), const double *tw (rsi), const double *x (rdx), double *y (rcx))
fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

#---------------- bit-reversal copy  x -> y ----------------
    movq    %rdx, %rax              # running x pointer
    movq    %rdi, %r10
    shrq    $1, %r10
    shlq    $4, %r10                # mask (scaled by 16 bytes) = (n/2)*16
    xorq    %r9, %r9                # r*16
    movq    %rdi, %r8               # i counter = n
.Lbr_loop:
    vmovupd (%rax), %xmm0
    vmovupd %xmm0, (%rcx,%r9)
    addq    $16, %rax
    movq    %r10, %r11              # mask
.Lbr_carry:
    testq   %r11, %r9
    jz      .Lbr_set
    xorq    %r11, %r9
    shrq    $1, %r11
    jmp     .Lbr_carry
.Lbr_set:
    orq     %r11, %r9
    decq    %r8
    jnz     .Lbr_loop

    cmpq    $1, %rdi
    je      .Lexit

#---------------- butterfly stages ----------------
    movq    $2, %r8                 # len
    movq    %rdi, %r10
    shrq    $1, %r10                # step = n/len

.Llen_loop:
    movq    %r8, %r9
    shrq    $1, %r9                 # half = len/2
    movq    %r10, %r11
    shlq    $4, %r11                # twiddle stride in bytes = 16*step
    movq    %rcx, %rax              # pa = y
    movq    %rdi, %r12
    shlq    $4, %r12
    addq    %rcx, %r12              # end = y + 16*n
    movq    %r8, %r13
    shlq    $4, %r13                # s stride = 16*len
    movq    %r9, %r14
    shlq    $4, %r14                # b offset = 16*half

    cmpq    $1, %r9
    je      .Lhalf1
    cmpq    $2, %r9
    je      .Lhalf2
    jmp     .Lhalfbig

#---- half == 1 : one complex butterfly per block --------
.Lhalf1:
    vmovupd (%rsi), %xmm7                   # wr , wi
    vmovddup %xmm7, %xmm5                   # wr , wr
    vshufpd $3, %xmm7, %xmm7, %xmm6         # wi , wi
.Lh1_s:
    vmovupd 16(%rax), %xmm1                 # br , bi
    vshufpd $1, %xmm1, %xmm1, %xmm2         # bi , br
    vmulpd  %xmm5, %xmm1, %xmm1
    vmulpd  %xmm6, %xmm2, %xmm2
    vaddsubpd %xmm2, %xmm1, %xmm1           # tr , ti
    vmovupd (%rax), %xmm0
    vsubpd  %xmm1, %xmm0, %xmm3
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rax)
    vmovupd %xmm3, 16(%rax)
    addq    %r13, %rax
    cmpq    %r12, %rax
    jb      .Lh1_s
    jmp     .Lnext_len

#---- half == 2 : two complex butterflies per block ------
.Lhalf2:
    vmovupd (%rsi), %xmm7
    vmovupd (%rsi,%r11), %xmm8
    vinsertf128 $1, %xmm8, %ymm7, %ymm7     # wr0 wi0 wr1 wi1
    vmovddup %ymm7, %ymm5                   # wr0 wr0 wr1 wr1
    vshufpd $15, %ymm7, %ymm7, %ymm6        # wi0 wi0 wi1 wi1
.Lh2_s:
    vmovupd (%rax,%r14), %ymm1
    vshufpd $5, %ymm1, %ymm1, %ymm2
    vmulpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddsubpd %ymm2, %ymm1, %ymm1
    vmovupd (%rax), %ymm0
    vsubpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    vmovupd %ymm3, (%rax,%r14)
    addq    %r13, %rax
    cmpq    %r12, %rax
    jb      .Lh2_s
    jmp     .Lnext_len

#---- half >= 4 : four complex butterflies per iteration -
.Lhalfbig:
    movq    %r11, %r15
    shlq    $1, %r15                        # 2 * twiddle stride
.Lhb_s:
    movq    %rax, %rbp                      # save row start
    movq    %rsi, %rbx                      # twiddle pointer
    movq    %r9, %rdx                       # j counter
.Lhb_j:
    vmovupd (%rbx), %xmm7
    vmovupd (%rbx,%r11), %xmm8
    vinsertf128 $1, %xmm8, %ymm7, %ymm7
    vmovddup %ymm7, %ymm5
    vshufpd $15, %ymm7, %ymm7, %ymm6
    addq    %r15, %rbx
    vmovupd (%rbx), %xmm9
    vmovupd (%rbx,%r11), %xmm10
    vinsertf128 $1, %xmm10, %ymm9, %ymm9
    vmovddup %ymm9, %ymm11
    vshufpd $15, %ymm9, %ymm9, %ymm12
    addq    %r15, %rbx

    vmovupd (%rax,%r14), %ymm1
    vmovupd 32(%rax,%r14), %ymm13
    vshufpd $5, %ymm1, %ymm1, %ymm2
    vshufpd $5, %ymm13, %ymm13, %ymm14
    vmulpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm11, %ymm13, %ymm13
    vmulpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm12, %ymm14, %ymm14
    vaddsubpd %ymm2, %ymm1, %ymm1
    vaddsubpd %ymm14, %ymm13, %ymm13
    vmovupd (%rax), %ymm0
    vmovupd 32(%rax), %ymm15
    vsubpd  %ymm1, %ymm0, %ymm3
    vsubpd  %ymm13, %ymm15, %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm13, %ymm15, %ymm15
    vmovupd %ymm0, (%rax)
    vmovupd %ymm15, 32(%rax)
    vmovupd %ymm3, (%rax,%r14)
    vmovupd %ymm4, 32(%rax,%r14)
    addq    $64, %rax
    subq    $4, %rdx
    jnz     .Lhb_j

    movq    %rbp, %rax
    addq    %r13, %rax
    cmpq    %r12, %rax
    jb      .Lhb_s

.Lnext_len:
    shlq    $1, %r8                         # len *= 2
    shrq    $1, %r10                        # step /= 2
    cmpq    %rdi, %r8
    jbe     .Llen_loop

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits

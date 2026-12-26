.globl bicg

.text

bicg:
    # System V: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, stack: r at 8(%rsp)
    movq    8(%rsp), %r10      # r pointer

    # ---- Clear s array (m elements) ----
    xorl    %eax, %eax         # j = 0
    movq    %rdi, %r11         # r11 = m
    shrq    $2, %r11
    shlq    $2, %r11           # r11 = floor(m/4)*4

    vxorps  %ymm0, %ymm0, %ymm0
.Lclear_vector:
    cmpq    %rax, %r11
    jle     .Lclear_scalar_start
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vector

.Lclear_scalar_start:
.Lclear_scalar:
    cmpq    %rax, %rdi
    jle     .Lclear_done
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_scalar
.Lclear_done:

    # ---- Main loop over rows ----
    movq    %rsi, %rsi         # row counter

.Lrow_loop:
    testq   %rsi, %rsi
    jle     .Ldone

    vxorps  %ymm2, %ymm2, %ymm2          # dot product accumulator
    vbroadcastsd (%r10), %ymm3           # r[i]

    xorl    %eax, %eax                  # j = 0

.Lvec_loop:
    cmpq    %rax, %r11
    jle     .Lreduce

    vmovupd (%rdx,%rax,8), %ymm4        # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm5         # p[j..j+3]

    vmulpd  %ymm4, %ymm5, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    vmulpd  %ymm4, %ymm3, %ymm0
    vmovupd (%rcx,%rax,8), %ymm5
    vaddpd  %ymm0, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lvec_loop

.Lreduce:
    # Reduce ymm2 (4 doubles) to scalar in xmm0
    vperm2f128 $1, %ymm2, %ymm2, %ymm1   # high lane -> ymm1
    vaddpd  %ymm1, %ymm2, %ymm2          # now ymm2 low 128 has sum
    vmovapd %xmm2, %xmm0                 # take low 128
    vmovapd %xmm0, %xmm1                 # copy
    vmovhlps %xmm0, %xmm1, %xmm0         # high 64 bits of xmm0 -> low
    vaddsd  %xmm0, %xmm1, %xmm0          # scalar sum in xmm0

    # Scalar tail
.Lscalar_tail:
    cmpq    %rax, %rdi
    jle     .Lstore_q

    movsd   (%rdx,%rax,8), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   (%rcx,%rax,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rcx,%rax,8)

    movsd   (%rdx,%rax,8), %xmm4
    mulsd   (%r9,%rax,8), %xmm4
    addsd   %xmm4, %xmm0

    incq    %rax
    jmp     .Lscalar_tail

.Lstore_q:
    movsd   %xmm0, (%r8)

    # Advance pointers
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %rdx
    addq    $8, %r10
    addq    $8, %r8
    decq    %rsi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

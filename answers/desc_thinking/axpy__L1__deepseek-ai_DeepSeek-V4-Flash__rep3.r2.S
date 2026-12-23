.globl axpy
.type axpy, @function

axpy:
    # System V AMD64 ABI:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    vbroadcastsd %xmm0, %ymm3        # ymm3 = [a, a, a, a]  (keep a in ymm3)
    vmovapd %xmm0, %xmm4             # xmm4 = a (for scalar path)
    
    xorl  %ecx, %ecx                 # i = 0
    movq  %rdi, %r8                  # r8 = n
    shrq  $2, %r8                    # vector_count = n / 4
    je    .Lscalar_prep              # if n < 4, go scalar

.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1   # x[i..i+3]
    vmovupd (%rdx, %rcx, 8), %ymm2   # y[i..i+3]

    # compute: y = a*x + y
    vmulpd  %ymm3, %ymm1, %ymm0      # ymm0 = a * x
    vaddpd  %ymm2, %ymm0, %ymm0      # ymm0 = a*x + y
    vmovupd %ymm0, (%rdx, %rcx, 8)   # store back

    addq  $4, %rcx
    decq  %r8
    jne   .Lvector_loop

.Lscalar_prep:
    movq  %rdi, %r8
    andq  $3, %r8                    # remainder = n % 4
    je    .Ldone

.Lscalar_loop:
    movsd  (%rsi, %rcx, 8), %xmm1    # x[i]
    mulsd  %xmm4, %xmm1              # a * x[i]
    addsd  (%rdx, %rcx, 8), %xmm1    # + y[i]
    movsd  %xmm1, (%rdx, %rcx, 8)    # store
    incq   %rcx
    decq   %r8
    jne    .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
.section .note.GNU-stack,"",@progbits

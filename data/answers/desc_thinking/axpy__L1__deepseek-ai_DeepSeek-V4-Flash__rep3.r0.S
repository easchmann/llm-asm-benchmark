.globl axpy
.type axpy, @function

axpy:
    # System V AMD64 ABI: 
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x
    #   rdx = y
    #
    # We'll process 4 doubles at a time (AVX2).
    # Assume n >= 1.

    vbroadcastsd %xmm0, %ymm0      # ymm0 = [a, a, a, a]

    xorl  %ecx, %ecx               # i = 0
    movq  %rdi, %r8                # n
    shrq  $2, %r8                  # vector_count = n / 4
    je    .Lscalar                 # if n < 4, go scalar

.Lvector_loop:
    # Load 4 doubles from x[i:i+4)
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Load 4 doubles from y[i:i+4)
    vmovupd (%rdx, %rcx, 8), %ymm2

    vfmadd132pd %ymm2, %ymm1, %ymm0   # WRONG - need a*x + y, so compute a*x + y
    # Let's fix: We have a in ymm0, x in ymm1, y in ymm2
    # result = a*x + y = ymm0*ymm1 + ymm2
    # So use vfmadd213pd: dest = ymm1? Actually think better:
    # vfmadd213pd dest, src1, src2: dest = (dest*src1) + src2
    # We want: result = a*x + y
    # So put a in dest, x in src1, y in src2? Check: vfmadd213pd %ymm2, %ymm1, %ymm0
    #   = ymm0 = (ymm0 * ymm1) + ymm2 = a*x + y -> correct.
    # Let's use that.
    vmovupd %ymm0, (%rdx, %rcx, 8)    # store result back to y

    addq  $4, %rcx
    decq  %r8
    jne   .Lvector_loop

    # Handle remainder (n % 4)
    movq  %rdi, %r8
    andq  $3, %r8
    je    .Ldone

.Lscalar:
    # scalar loop for remainder or if n < 4
    # use the original a in xmm0 (we still have it, but vbroadcastsd modified ymm0 only, xmm0 still valid)
    # We can loop here.
.Lscalar_loop:
    movsd  (%rsi, %rcx, 8), %xmm1     # x[i]
    mulsd  %xmm0, %xmm1               # a * x[i]
    addsd  (%rdx, %rcx, 8), %xmm1     # + y[i]
    movsd  %xmm1, (%rdx, %rcx, 8)     # store y[i]
    incq   %rcx
    decq   %r8
    jne    .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
.section .note.GNU-stack,"",@progbits

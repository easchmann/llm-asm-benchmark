#include <x86intrin.h>

.text
.globl atax
.type atax, @function
.align 32
atax:
    # Function prologue
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
    movq %rdi, %r12         # r12 = m
    movq %rsi, %r13         # r13 = n
    movq %rdx, %r14         # r14 = A
    movq %rcx, %r15         # r15 = x
    # r8 = y, r9 = tmp already in registers

    # 1. Zero y[0..n-1]
    testq %r13, %r13
    jz .L_end_func          # n >= 1 per spec, but safe guard
    xorl %eax, %eax
    vxorps %ymm0, %ymm0, %ymm0
    movq %r8, %rdi          # dest = y
    movq %r13, %rcx         # count = n
    shrq $4, %rcx           # process 4 doubles (32 bytes) per iter
    jz .L_zero_y_scalar
.L_zero_y_vec:
    vmovapd %ymm0, (%rdi)
    vmovapd %ymm0, 32(%rdi)
    vmovapd %ymm0, 64(%rdi)
    vmovapd %ymm0, 96(%rdi)
    addq $128, %rdi
    decq %rcx
    jnz .L_zero_y_vec
    # Handle remainder (n % 4)
    movq %r13, %rcx
    andq $3, %rcx
    jz .L_y_zeroed
.L_zero_y_scalar:
    vmovq %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .L_zero_y_scalar
.L_y_zeroed:

    # 2. Main loop over rows i = 0..m-1
    xorq %rdi, %rdi         # i = 0
.L_outer_loop:
    # Compute tmp[i] = dot(A[i], x)
    # A_row = r14 + i * n * 8
    movq %r14, %rax
    imulq %r13, %rdi        # i * n
    leaq (%rax,%rdi,8), %rbx # rbx = &A[i][0]
    # Restore i for later use
    movq %r12, %rax         # dummy, will use separate counter
    # Actually, better keep i in rdi, compute offset differently
    # Let's redo: keep i in rdi. Compute A_row = A + i * n * 8
    # We have r12=m, r13=n, r14=A, r15=x
    # At top of loop, rdi = i
    movq %r14, %rax
    imulq %r13, %rdi        # rdi = i * n
    leaq (%rax,%rdi,8), %rbx # rbx = A_row
    # Now rdi is clobbered (i*n). Save i elsewhere.
    # Use rbp for i counter.
    # Let's restart register assignment cleanly.

    # --- Register Reassignment ---
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # r8  = y
    # r9  = tmp
    # rbp = i (loop counter 0..m-1)
    # rbx = A_row pointer
    # rcx, rdx, rsi, rdi, rax, r10, r11 = temporaries

    movq %r12, %rbp         # m
    xorq %rdi, %rdi         # i = 0 (use rdi for i)

.L_outer_loop:
    # rbx = A + i * n * 8
    movq %r14, %rax
    imulq %r13, %rdi
    leaq (%rax,%rdi,8), %rbx

    # Dot product: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd %ymm0, %ymm0, %ymm0    # sum0
    vxorpd %ymm1, %ymm1, %ymm1    # sum1
    vxorpd %ymm2, %ymm2, %ymm2    # sum2
    vxorpd %ymm3, %ymm3, %ymm3    # sum3
    movq %r13, %rcx               # n
    xorq %rsi, %rsi               # j = 0
    shrq $4, %rcx                 # process 4 doubles per loop (ymm = 4 doubles)
    jz .L_dot_scalar
.L_dot_vec:
    vmovupd (%rbx,%rsi,8), %ymm4
    vmovupd (%r15,%rsi,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd 32(%rbx,%rsi,8), %ymm4
    vmovupd 32(%r15,%rsi,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    vmovupd 64(%rbx,%rsi,8), %ymm4
    vmovupd 64(%r15,%rsi,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd 96(%rbx,%rsi,8), %ymm4
    vmovupd 96(%r15,%rsi,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    addq $16, %rsi                # 4 vectors * 4 doubles = 16 elements
    decq %rcx
    jnz .L_dot_vec
    # Horizontal sum of ymm0..3
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # scalar remainder
    movq %r13, %rcx
    andq $15, %rcx
    jz .L_dot_done
.L_dot_scalar:
    vmovsd (%rbx,%rsi,8), %xmm4
    vmulsd (%r15,%rsi,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    incq %rsi
    decq %rcx
    jnz .L_dot_scalar
.L_dot_done:
    # Store tmp[i]
    vmovsd %xmm0, (%r9,%rdi,8)

    # 3. Update y: y[j] += A[i][j] * tmp[i]
    # Broadcast tmp[i] to ymm
    vbroadcastsd (%r9,%rdi,8), %ymm4
    movq %r13, %rcx
    xorq %rsi, %rsi
    shrq $4, %rcx
    jz .L_update_y_scalar
.L_update_y_vec:
    vmovupd (%rbx,%rsi,8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vaddpd (%r8,%rsi,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rsi,8)

    vmovupd 32(%rbx,%rsi,8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vaddpd 32(%r8,%rsi,8), %ymm0, %ymm0
    vmovupd %ymm0, 32(%r8,%rsi,8)

    vmovupd 64(%rbx,%rsi,8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vaddpd 64(%r8,%rsi,8), %ymm0, %ymm0
    vmovupd %ymm0, 64(%r8,%rsi,8)

    vmovupd 96(%rbx,%rsi,8), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vaddpd 96(%r8,%rsi,8), %ymm0, %ymm0
    vmovupd %ymm0, 96(%r8,%rsi,8)

    addq $16, %rsi
    decq %rcx
    jnz .L_update_y_vec
    # Scalar remainder
    movq %r13, %rcx
    andq $15, %rcx
    jz .L_update_y_done
.L_update_y_scalar:
    vmovsd (%rbx,%rsi,8), %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vaddsd (%r8,%rsi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rsi,8)
    incq %rsi
    decq %rcx
    jnz .L_update_y_scalar
.L_update_y_done:

    # Next row
    incq %rdi
    cmpq %rbp, %rdi
    jl .L_outer_loop

.L_end_func:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax

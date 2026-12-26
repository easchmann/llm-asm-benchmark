.section .text
.balign 32
.globl heat3d
.type heat3d, @function

heat3d:
    # void heat3d(long tsteps, long n, double *A, double *B)
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # n2 = n*n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %rbx          # n2

    # n8 = n*8
    leaq    (%r13,%r13,4), %rbp
    leaq    (%rbp,%r13,2), %rbp # n*8
    # n28 = n2*8
    leaq    (%rbx,%rbx,4), %r8
    leaq    (%r8,%rbx,2), %r8   # n2*8

    # n_minus_2 = n-2
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r9           # n_minus_2 (bound for i,j,k)

    # Broadcast constants
    vbroadcastsd .LCm2(%rip), %ymm14   # -2.0
    vbroadcastsd .LC0125(%rip), %ymm15 # 0.125

    testq   %r12, %r12
    jle     .Lfinish

.Ltsteps:
    # src = %r14, dst = %r15
    # Loop i from 1 to n-2
    movq    $1, %r10            # i

.Lloop_i:
    cmpq    %r9, %r10
    jg      .Lend_i

    # Loop j from 1 to n-2
    movq    $1, %r11            # j

.Lloop_j:
    cmpq    %r9, %r11
    jg      .Lend_j

    # Base index for (i,j): base = (i*n + j)*n
    movq    %r10, %rax
    imulq   %r13, %rax          # i*n
    addq    %r11, %rax          # i*n + j
    imulq   %r13, %rax          # (i*n + j)*n
    # %rax = base index (k=0)

    # k from 1 to n-2, step 4
    movq    $1, %rcx            # k

.Lloop_k:
    cmpq    %r9, %rcx
    jg      .Lend_k

    # Check if k+3 <= n-2
    leaq    3(%rcx), %rdx
    cmpq    %r9, %rdx
    jg      .Lscalar_k

    # Vectorized k loop
    # Addresses:
    leaq    (%rax,%rcx), %rdx           # base + k
    leaq    (%r14,%rdx,8), %rsi         # src + (base+k)*8
    leaq    (%r15,%rdx,8), %rdi         # dst + (base+k)*8

    # Load center (k..k+3)
    vmovupd (%rsi), %ymm0
    # Load left (k-1..k+2)
    vmovupd -8(%rsi), %ymm1
    # Load right (k+1..k+4)
    vmovupd 8(%rsi), %ymm2

    # D_k = left + right - 2*center
    vmulpd  %ymm14, %ymm0, %ymm3        # -2*center
    vaddpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3         # D_k in %ymm3

    # D_j: down (j-1) and up (j+1)
    leaq    (%rsi,%rbp), %rdx
    vmovupd (%rdx), %ymm1               # up
    leaq    -(%rbp)(%rsi), %rdx
    vmovupd (%rdx), %ymm2               # down

    # D_j = down + up - 2*center
    vmulpd  %ymm14, %ymm0, %ymm4        # -2*center
    vaddpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4         # D_j in %ymm4

    # D_i: back (i-1) and front (i+1)
    leaq    (%rsi,%r8), %rdx
    vmovupd (%rdx), %ymm1               # front
    leaq    -(%r8)(%rsi), %rdx
    vmovupd (%rdx), %ymm2               # back

    # D_i = back + front - 2*center
    vmulpd  %ymm14, %ymm0, %ymm5        # -2*center
    vaddpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5         # D_i in %ymm5

    # Sum D = D_i + D_j + D_k
    vaddpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm5, %ymm3, %ymm3

    # Multiply by 0.125
    vmulpd  %ymm15, %ymm3, %ymm3

    # Add center
    vaddpd  %ymm0, %ymm3, %ymm3

    # Store to dst
    vmovupd %ymm3, (%rdi)

    # Increment k by 4
    addq    $4, %rcx
    jmp     .Lloop_k

.Lscalar_k:
    # Scalar fallback for remaining k (1,2,3 elements)
    movq    %rcx, %rdx
.Lscalar_loop:
    cmpq    %r9, %rdx
    jg      .Lend_k

    # Compute index = base + k
    leaq    (%rax,%rdx), %rcx           # index
    leaq    (%r14,%rcx,8), %rsi         # src address
    leaq    (%r15,%rcx,8), %rdi         # dst address

    # Load center
    vmovsd  (%rsi), %xmm0
    # left
    vmovsd  -8(%rsi), %xmm1
    # right
    vmovsd  8(%rsi), %xmm2
    # down
    leaq    -(%rbp)(%rsi), %rcx
    vmovsd  (%rcx), %xmm3
    # up
    leaq    (%rbp)(%rsi), %rcx
    vmovsd  (%rcx), %xmm4
    # back
    leaq    -(%r8)(%rsi), %rcx
    vmovsd  (%rcx), %xmm5
    # front
    leaq    (%r8)(%rsi), %rcx
    vmovsd  (%rcx), %xmm6

    # D_k = left + right - 2*center
    vmulsd  %xmm14, %xmm0, %xmm7
    vaddsd  %xmm1, %xmm7, %xmm7
    vaddsd  %xmm2, %xmm7, %xmm7

    # D_j = down + up - 2*center
    vmulsd  %xmm14, %xmm0, %xmm8
    vaddsd  %xmm3, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8

    # D_i = back + front - 2*center
    vmulsd  %xmm14, %xmm0, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9

    # Sum
    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7

    # *0.125
    vmulsd  %xmm15, %xmm7, %xmm7

    # +center
    vaddsd  %xmm0, %xmm7, %xmm7

    # Store
    vmovsd  %xmm7, (%rdi)

    incq    %rdx
    jmp     .Lscalar_loop

.Lend_k:
    incq    %r11                        # j++
    jmp     .Lloop_j

.Lend_j:
    incq    %r10                        # i++
    jmp     .Lloop_i

.Lend_i:
    # Swap src and dst for next tstep
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    decq    %r12
    jne     .Ltsteps

.Lfinish:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.LCm2:
    .long 0x00000000
    .long 0xc0000000        # -2.0
.LC0125:
    .long 0x00000000
    .long 0x3fc00000        # 0.125

.size heat3d, .-heat3d


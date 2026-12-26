# heat3d - 3D 7-point heat-equation stencil
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Index of element (i,j,k): ((i*n + j)*n + k)
# Byte offsets of the six neighbours of a point p:
#   (i+1,j,k): +8*n*n   (i-1,j,k): -8*n*n
#   (i,j+1,k): +8*n     (i,j-1,k): -8*n
#   (i,j,k+1): +8       (i,j,k-1): -8
# The arithmetic reproduces the C expression tree exactly so results are
# bit-identical to the scalar reference.

    .text
    .p2align 4
    .globl heat3d
    .type heat3d, @function

# Sweep macro: dst <- src + 0.125*(sum of the three second differences)
#   \src, \dst : registers holding the base pointers
# Uses: rbx=i, rbp=j, r10=m=n-2, r11=loop count, r12=src k-pointer,
#       r13=dst k-pointer, r8=+8n, r9=+8n^2, r14=-8n, r15=-8n^2,
#       ymm12 = broadcast 0.125. Preserves rdi, rsi, rdx, rcx.
.macro SWEEP src, dst
    movq $1, %rbx                       # i = 1
.Li\@:
    movq $1, %rbp                       # j = 1
.Lj\@:
    # r12/r13 = base + ((i*n + j)*n + 1) * 8   -> element (i,j,1)
    movq %rbx, %rax
    imulq %rsi, %rax
    addq %rbp, %rax
    imulq %rsi, %rax
    leaq 8(\src,%rax,8), %r12
    leaq 8(\dst,%rax,8), %r13

    movq %r10, %r11
    shrq $2, %r11                       # number of full 4-wide vectors
    jz .Ltail\@
    .p2align 4
.Lvec\@:
    vmovupd (%r12), %ymm0               # c = src(i,j,k..k+3)
    vaddpd %ymm0, %ymm0, %ymm1          # 2.0*c
    vmovupd (%r12,%r9), %ymm2           # (i+1,j,k)
    vsubpd %ymm1, %ymm2, %ymm2          # (i+1) - 2c
    vaddpd (%r12,%r15), %ymm2, %ymm2    # + (i-1)
    vmulpd %ymm12, %ymm2, %ymm2         # s1 = 0.125*(...)
    vmovupd (%r12,%r8), %ymm3           # (i,j+1,k)
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd (%r12,%r14), %ymm3, %ymm3    # + (i,j-1,k)
    vmulpd %ymm12, %ymm3, %ymm3         # s2
    vaddpd %ymm3, %ymm2, %ymm2          # s1 + s2
    vmovupd 8(%r12), %ymm3              # (i,j,k+1)
    vsubpd %ymm1, %ymm3, %ymm3
    vaddpd -8(%r12), %ymm3, %ymm3       # + (i,j,k-1)
    vmulpd %ymm12, %ymm3, %ymm3         # s3
    vaddpd %ymm3, %ymm2, %ymm2          # + s3
    vaddpd %ymm0, %ymm2, %ymm2          # + c
    vmovupd %ymm2, (%r13)
    addq $32, %r12
    addq $32, %r13
    decq %r11
    jnz .Lvec\@
.Ltail\@:
    movq %r10, %r11
    andq $3, %r11                       # remaining k's (0..3)
    jz .Lrowdone\@
.Lscal\@:
    vmovsd (%r12), %xmm0
    vaddsd %xmm0, %xmm0, %xmm1
    vmovsd (%r12,%r9), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%r12,%r15), %xmm2, %xmm2
    vmulsd %xmm12, %xmm2, %xmm2
    vmovsd (%r12,%r8), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd (%r12,%r14), %xmm3, %xmm3
    vmulsd %xmm12, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd 8(%r12), %xmm3
    vsubsd %xmm1, %xmm3, %xmm3
    vaddsd -8(%r12), %xmm3, %xmm3
    vmulsd %xmm12, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r13)
    addq $8, %r12
    addq $8, %r13
    decq %r11
    jnz .Lscal\@
.Lrowdone\@:
    addq $1, %rbp                       # j++
    cmpq %r10, %rbp                     # while (j <= n-2)
    jle .Lj\@
    addq $1, %rbx                       # i++
    cmpq %r10, %rbx                     # while (i <= n-2)
    jle .Li\@
.endm

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r8
    shlq $3, %r8                        # r8  =  8*n     (j stride, bytes)
    movq %rsi, %r9
    imulq %rsi, %r9
    shlq $3, %r9                        # r9  =  8*n*n   (i stride, bytes)
    movq %r8, %r14
    negq %r14                           # r14 = -8*n
    movq %r9, %r15
    negq %r15                           # r15 = -8*n*n
    leaq -2(%rsi), %r10                 # r10 = n-2 (interior extent)

    vbroadcastsd .LC_eighth(%rip), %ymm12   # 0.125 in all lanes

.Ltloop:
    SWEEP %rdx, %rcx                    # B <- stencil(A)
    SWEEP %rcx, %rdx                    # A <- stencil(B)
    decq %rdi
    jnz .Ltloop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size heat3d, .-heat3d

    .section .rodata.cst8,"aM",@progbits,8
    .p2align 3
.LC_eighth:
    .quad 0x3FC0000000000000            # 0.125

    .section .note.GNU-stack,"",@progbits

# heat3d: 3-D heat-equation stepper, x86-64 SysV, GNU as (AT&T), AVX.
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Each step computes dst = src + 0.125*dx2 + 0.125*dy2 + 0.125*dz2 on the
# interior points, where dK2 = (lo - 2*c) + hi along axis K. Steps alternate
# A->B and B->A, so 2*tsteps passes are run. Boundaries are never written.
#
# Register map (all loop state lives in registers, no calls, no stack frame
# beyond the callee-saved pushes):
#   rbp  remaining passes (2*tsteps)
#   r12  n
#   r15  n-2 (interior count per axis; also the k-loop trip count)
#   r9   rowb  = 8*n          (byte stride of j)
#   r8   planeb= 8*n*n        (byte stride of i)
#   r14  -rowb
#   r13  -planeb
#   r10  S, current source base
#   r11  delta = D - S, byte offset from source address to destination address
#   rbx  i counter, rsi plane pointer (S + i*planeb)
#   rdi  j counter, rdx row pointer (k = 1 of current j row)
#   rax  centre pointer for the current k run, rcx k-run remaining
#   ymm3 broadcast 0.125

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Ldone
    cmpq $3, %rsi
    jl .Ldone

    leaq (%rdi,%rdi), %rbp        # passes = 2*tsteps
    movq %rsi, %r12               # n
    leaq -2(%rsi), %r15           # n-2
    movq %r12, %r9
    shlq $3, %r9                  # rowb = 8*n
    movq %r9, %r8
    imulq %r12, %r8               # planeb = 8*n*n
    movq %r9, %r14
    negq %r14                     # -rowb
    movq %r8, %r13
    negq %r13                     # -planeb
    movq %rdx, %r10               # S = A
    movq %rcx, %r11
    subq %rdx, %r11               # delta = B - A
    vbroadcastsd .LC_EIGHTH(%rip), %ymm3

.Lpass:
    movq $1, %rbx                 # i = 1
    leaq (%r10,%r8), %rsi         # plane for i = 1
.Li:
    leaq (%rsi,%r9), %rdx         # row j = 1, k = 0
    addq $8, %rdx                 # k = 1
    movq $1, %rdi                 # j = 1
.Lj:
    movq %rdx, %rax               # centre pointer for k = 1
    movq %r15, %rcx               # k count = n-2

    # ---- vector loop: 4 doubles per iteration ----
.Lkv:
    cmpq $4, %rcx
    jb .Lkt

    vmovupd (%rax), %ymm0                 # c
    vaddpd %ymm0, %ymm0, %ymm1            # 2c

    # x axis (k neighbours)
    vmovupd -8(%rax), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2            # xm - 2c
    vaddpd 8(%rax), %ymm2, %ymm2          # + xp
    vmulpd %ymm3, %ymm2, %ymm2            # 0.125 * dx
    vaddpd %ymm2, %ymm0, %ymm0            # c += 0.125*dx

    # y axis (j neighbours)
    vmovupd (%rax,%r14), %ymm2            # ym
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%rax,%r9), %ymm2, %ymm2       # + yp
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # z axis (i neighbours)
    vmovupd (%rax,%r13), %ymm2            # zm
    vsubpd %ymm1, %ymm2, %ymm2
    vaddpd (%rax,%r8), %ymm2, %ymm2       # + zp
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%rax,%r11)            # dst

    addq $32, %rax
    subq $4, %rcx
    jmp .Lkv

    # ---- scalar tail ----
.Lkt:
    testq %rcx, %rcx
    jz .Lkd
.Lks:
    vmovsd (%rax), %xmm0
    vaddsd %xmm0, %xmm0, %xmm1            # 2c
    vmovsd -8(%rax), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd 8(%rax), %xmm2, %xmm2
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    vmovsd (%rax,%r14), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%rax,%r9), %xmm2, %xmm2
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    vmovsd (%rax,%r13), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vaddsd (%rax,%r8), %xmm2, %xmm2
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    vmovsd %xmm0, (%rax,%r11)

    addq $8, %rax
    decq %rcx
    jnz .Lks

.Lkd:
    addq %r9, %rdx                        # next j row
    incq %rdi
    cmpq %r15, %rdi
    jbe .Lj

    addq %r8, %rsi                        # next i plane
    incq %rbx
    cmpq %r15, %rbx
    jbe .Li

    # swap roles: S' = D = S + delta, delta' = -delta
    addq %r11, %r10
    negq %r11
    decq %rbp
    jnz .Lpass

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC_EIGHTH:
    .double 0.125

    .section .note.GNU-stack,"",@progbits

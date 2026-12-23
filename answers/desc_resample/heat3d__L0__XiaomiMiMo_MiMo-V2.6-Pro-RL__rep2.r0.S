        .text
        .globl  heat3d
        .type   heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#
#   SysV args:  rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Layout: element (i,j,k) is at base + 8*((i*n + j)*n + k)
#   S1 = 8*n        (stride between j and j+1)     -> r14
#   S2 = 8*n*n      (stride between i and i+1)     -> r15
#   delta = B - A                                  -> r9   (so dst element = src element + r9)
#
# Registers:
#   r14  = S1            r15 = S2        r10 = -S2       r11 = -S1    r9 = delta
#   rbx  = base of the array currently used as source
#   rdi  = number of sweeps left (2*tsteps)
#   rsi  = n-2 (interior extent of every dimension)
#   rdx  = pointer to source element (i,j,1)
#   r8   = pointer to source element (i,j,k) of the current k loop
#   r12  = i counter,  r13 = j counter
#   rax  = scalar tail counter,  rcx = vector step counter
#
# ymm14 = 2.0 broadcast,  ymm15 = 0.125 broadcast

        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %r14
        shlq    $3, %r14                # r14 = 8n = S1
        movq    %r14, %r15
        imulq   %rsi, %r15              # r15 = 8n*n = S2
        movq    %r15, %r10
        negq    %r10                    # r10 = -S2
        movq    %r14, %r11
        negq    %r11                    # r11 = -S1
        movq    %rcx, %r9
        subq    %rdx, %r9               # r9 = B - A
        leaq    -2(%rsi), %rsi          # rsi = n-2
        movq    %rdx, %rbx              # rbx = base of source array
        leaq    (%rdi,%rdi), %rdi       # rdi = 2*tsteps sweeps (A->B, B->A)

        vbroadcastsd .Ltwo(%rip),   %ymm14
        vbroadcastsd .Lh125(%rip),  %ymm15

        testq   %rdi, %rdi
        je      .Ldone

        .p2align 4
.Lsweep:
        # address of source element (1,1,1)
        leaq    (%rbx,%r15), %rdx
        leaq    8(%rdx,%r14,1), %rdx
        movq    %rsi, %r12              # i counter = n-2

        .p2align 4
.Liloop:
        movq    %rsi, %r13              # j counter = n-2

        .p2align 4
.Ljloop:
        movq    %rdx, %r8               # r8 -> element (i,j,1)
        movq    %rsi, %rax
        andq    $3, %rax                # scalar tail count (0..3)
        movq    %rsi, %rcx
        shrq    $2, %rcx                # number of 4-wide vector steps

        testq   %rcx, %rcx
        je      .Lscalar

        .p2align 4
.Lvloop:
        vmovupd   (%r8),         %ymm0  # A[i][j][k]
        vmovupd   -8(%r8),       %ymm6  # A[i][j][k-1]
        vmovupd   8(%r8),        %ymm5  # A[i][j][k+1]
        vmovupd   (%r8,%r10,1),  %ymm1  # A[i-1][j][k]
        vmovupd   (%r8,%r15,1),  %ymm2  # A[i+1][j][k]
        vmovupd   (%r8,%r11,1),  %ymm3  # A[i][j-1][k]
        vmovupd   (%r8,%r14,1),  %ymm4  # A[i][j+1][k]

        vmulpd    %ymm14, %ymm0, %ymm7  # t = 2.0*a
        vsubpd    %ymm7,  %ymm2, %ymm8  # A[i+1][j][k] - t
        vaddpd    %ymm1,  %ymm8, %ymm8  # + A[i-1][j][k]
        vsubpd    %ymm7,  %ymm4, %ymm9  # A[i][j+1][k] - t
        vaddpd    %ymm3,  %ymm9, %ymm9  # + A[i][j-1][k]
        vsubpd    %ymm7,  %ymm5, %ymm2  # A[i][j][k+1] - t
        vaddpd    %ymm6,  %ymm2, %ymm2  # + A[i][j][k-1]
        vmulpd    %ymm15, %ymm8, %ymm8  # * 0.125
        vmulpd    %ymm15, %ymm9, %ymm9
        vmulpd    %ymm15, %ymm2, %ymm2
        vaddpd    %ymm9,  %ymm8, %ymm8  # ((v1+v2)+v3)
        vaddpd    %ymm2,  %ymm8, %ymm8
        vaddpd    %ymm0,  %ymm8, %ymm8  # + a
        vmovupd   %ymm8, (%r8,%r9,1)    # store into destination array

        addq      $32, %r8
        decq      %rcx
        jnz       .Lvloop

.Lscalar:
        testq     %rax, %rax
        je        .Lnextj

        .p2align 4
.Lsloop:
        vmovsd    (%r8),         %xmm0
        vmovsd    -8(%r8),       %xmm6
        vmovsd    8(%r8),        %xmm5
        vmovsd    (%r8,%r10,1),  %xmm1
        vmovsd    (%r8,%r15,1),  %xmm2
        vmovsd    (%r8,%r11,1),  %xmm3
        vmovsd    (%r8,%r14,1),  %xmm4

        vmulsd    %xmm14, %xmm0, %xmm7
        vsubsd    %xmm7,  %xmm2, %xmm8
        vaddsd    %xmm1,  %xmm8, %xmm8
        vsubsd    %xmm7,  %xmm4, %xmm9
        vaddsd    %xmm3,  %xmm9, %xmm9
        vsubsd    %xmm7,  %xmm5, %xmm2
        vaddsd    %xmm6,  %xmm2, %xmm2
        vmulsd    %xmm15, %xmm8, %xmm8
        vmulsd    %xmm15, %xmm9, %xmm9
        vmulsd    %xmm15, %xmm2, %xmm2
        vaddsd    %xmm9,  %xmm8, %xmm8
        vaddsd    %xmm2,  %xmm8, %xmm8
        vaddsd    %xmm0,  %xmm8, %xmm8
        vmovsd    %xmm8, (%r8,%r9,1)

        addq      $8, %r8
        decq      %rax
        jnz       .Lsloop

.Lnextj:
        addq      %r14, %rdx              # next j: (i,j+1,1)
        decq      %r13
        jnz       .Ljloop

        leaq      (%rdx,%r14,2), %rdx     # next i: (i+1,1,1)
        decq      %r12
        jnz       .Liloop

        # swap roles of A and B for the next sweep
        addq      %r9, %rbx               # new source base = old destination base
        negq      %r9                     # delta := -delta
        decq      %rdi
        jnz       .Lsweep

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.Ltwo:  .double 2.0
.Lh125: .double 0.125

# heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# Each time step does A -> B, then B -> A, on interior points only.

        .section .rodata
        .align 8
.LC_eighth:
        .double 0.125

        .text

# One sweep from src (%r10) into dst (%r11).
# Fixed registers used here:
#   %rsi = n
#   %r8  = row stride in bytes (n*8),     %rdx = -row stride
#   %r9  = plane stride in bytes (n*n*8), %rcx = -plane stride
#   %ymm15 = 0.125 in all four lanes
.macro SWEEP
        movq    $1, %r12                # i = 1
.Li\@:
        movq    $1, %r13                # j = 1
.Lj\@:
        # byte offset of element (i, j, 1) = ((i*n + j)*n + 1) * 8
        movq    %r12, %rax
        imulq   %rsi, %rax
        addq    %r13, %rax
        imulq   %rsi, %rax
        incq    %rax
        shlq    $3, %rax
        leaq    (%r10,%rax), %r14       # p = &src(i, j, 1)
        leaq    (%r11,%rax), %r15       # q = &dst(i, j, 1)
        leaq    -2(%rsi), %rbx          # count = n - 2
        cmpq    $4, %rbx
        jb      .Lscal\@

        # Vector loop: 4 doubles per iteration
.Lvec\@:
        vmovupd (%r14), %ymm0                   # a
        vaddpd  %ymm0, %ymm0, %ymm1             # 2a

        vmovupd (%r14,%r9), %ymm2               # A[i+1]
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r14,%rcx), %ymm2, %ymm2       # + A[i-1]
        vmulpd  %ymm15, %ymm2, %ymm2

        vmovupd (%r14,%r8), %ymm3               # A[j+1]
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r14,%rdx), %ymm3, %ymm3       # + A[j-1]
        vmulpd  %ymm15, %ymm3, %ymm3

        vmovupd 8(%r14), %ymm4                  # A[k+1]
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%r14), %ymm4, %ymm4          # + A[k-1]
        vmulpd  %ymm15, %ymm4, %ymm4

        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%r15)

        addq    $32, %r14
        addq    $32, %r15
        subq    $4, %rbx
        cmpq    $4, %rbx
        jae     .Lvec\@

        # Scalar loop for the remaining elements
.Lscal\@:
        testq   %rbx, %rbx
        jz      .Ldone\@
.Lsl\@:
        vmovsd  (%r14), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1

        vmovsd  (%r14,%r9), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r14,%rcx), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2

        vmovsd  (%r14,%r8), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r14,%rdx), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3

        vmovsd  8(%r14), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%r14), %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4

        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15)

        addq    $8, %r14
        addq    $8, %r15
        decq    %rbx
        jnz     .Lsl\@

.Ldone\@:
        leaq    -1(%rsi), %rax          # loop limit n - 1
        incq    %r13
        cmpq    %rax, %r13
        jb      .Lj\@
        incq    %r12
        cmpq    %rax, %r12
        jb      .Li\@
.endm

        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rcx                    # save B at (%rsp)

        movq    %rdx, %rbp              # rbp = A
        leaq    (,%rsi,8), %r8          # row stride in bytes
        movq    %r8, %r9
        imulq   %rsi, %r9               # plane stride in bytes
        movq    %r8, %rdx
        negq    %rdx                    # -row stride
        movq    %r9, %rcx
        negq    %rcx                    # -plane stride
        vbroadcastsd .LC_eighth(%rip), %ymm15

.Ltstep:
        movq    %rbp, %r10              # src = A
        movq    (%rsp), %r11            # dst = B
        SWEEP
        xchgq   %r10, %r11              # src = B, dst = A
        SWEEP
        decq    %rdi
        jnz     .Ltstep

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits

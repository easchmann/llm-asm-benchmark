.text
.globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# SysV AMD64 ABI:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi1d:
    pushq   %rbx                # tsteps counter
    pushq   %r12                # inner count = n - 2
    pushq   %r13                # A base
    pushq   %r14                # B base

    movq    %rdi, %rbx          # tsteps
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # B

    # Nothing to do if n < 3 or tsteps <= 0
    cmpq    $3, %rsi
    jl      .Lexit
    testq   %rbx, %rbx
    jle     .Lexit

    leaq    -2(%rsi), %r12      # r12 = n - 2  (number of interior cells)

    # ymm7 = [1/3, 1/3, 1/3, 1/3]
    vbroadcastsd .LoneThird(%rip), %ymm7

.Lstep:
    # ---------- Sweep 1 ----------
    # For idx = 0 .. n-3:
    #     B[1 + idx] = (A[idx] + A[idx+1] + A[idx+2]) / 3.0
    movq    %r13, %rdi          # base for A[idx]
    leaq    8(%r14), %rsi       # base for B[1 + idx]

    xorq    %r8, %r8

.L1vec:
    movq    %r12, %rax
    subq    %r8, %rax           # remaining
    cmpq    $4, %rax
    jb      .L1tail

    # 4 interior cells at a time.
    # v0 = [A[idx]..A[idx+3]]
    # v1 = [A[idx+1]..A[idx+4]]
    # v2 = [A[idx+2]..A[idx+5]]
    # sum = v0 + v1 + v2 = [s(idx), s(idx+1), s(idx+2), s(idx+3)]
    vmovups (%rdi,%r8,8),  %ymm0
    vmovups 8(%rdi,%r8,8), %ymm1
    vmovups 16(%rdi,%r8,8),%ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    vmovups %ymm0, (%rsi,%r8,8)     # write B[1+idx .. 4+idx]

    addq    $4, %r8
    jmp     .L1vec

.L1tail:
    cmpq    %r12, %r8
    jae     .L1done

.L1scalar:
    cmpq    %r12, %r8
    jae     .L1done

    vmovsd  (%rdi,%r8,8),  %xmm0        # A[idx]
    vaddsd  8(%rdi,%r8,8), %xmm0, %xmm0 # + A[idx+1]
    vaddsd  16(%rdi,%r8,8),%xmm0, %xmm0 # + A[idx+2]
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r8,8)         # B[1+idx]

    incq    %r8
    jmp     .L1scalar

.L1done:
    # ---------- Sweep 2 ----------
    # For idx = 0 .. n-3:
    #     A[1 + idx] = (B[idx] + B[idx+1] + B[idx+2]) / 3.0
    movq    %r14, %rdi          # base for B[idx]
    leaq    8(%r13), %rsi       # base for A[1 + idx]

    xorq    %r8, %r8

.L2vec:
    movq    %r12, %rax
    subq    %r8, %rax
    cmpq    $4, %rax
    jb      .L2tail

    vmovups (%rdi,%r8,8),  %ymm0
    vmovups 8(%rdi,%r8,8), %ymm1
    vmovups 16(%rdi,%r8,8),%ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    vmovups %ymm0, (%rsi,%r8,8)

    addq    $4, %r8
    jmp     .L2vec

.L2tail:
    cmpq    %r12, %r8
    jae     .L2done

.L2scalar:
    cmpq    %r12, %r8
    jae     .L2done

    vmovsd  (%rdi,%r8,8),  %xmm0
    vaddsd  8(%rdi,%r8,8), %xmm0, %xmm0
    vaddsd  16(%rdi,%r8,8),%xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r8,8)

    incq    %r8
    jmp     .L2scalar

.L2done:
    decq    %rbx
    jnz     .Lstep

.Lexit:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.align 8
.LoneThird:
    .quad   0x3FD5555555555555      # 1.0 / 3.0

.text

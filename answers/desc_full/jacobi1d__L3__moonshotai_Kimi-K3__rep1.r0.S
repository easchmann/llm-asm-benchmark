    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Strictly interior update (indices 1 .. n-2), boundaries unchanged.
# A and B do not overlap, so each sweep can be done independently.

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    -2(%rsi), %rax                  # m = n - 2  (# interior elements)
    vbroadcastsd .LCthird(%rip), %ymm7      # 1/3 in all four lanes

.Ltime_loop:
    # ---- sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----
    xorl    %r8d, %r8d                      # j = 0  (element index i = j+1)
.Lvec1:
    leaq    4(%r8), %r9
    cmpq    %rax, %r9                       # j+4 > m ?
    jg      .Ltail1
    vmovupd   (%rdx,%r8,8), %ymm0           # A[j+0..j+3]
    vmovupd  8(%rdx,%r8,8), %ymm1           # A[j+1..j+4]
    vmovupd 16(%rdx,%r8,8), %ymm2           # A[j+2..j+5]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rcx,%r8,8)            # B[j+1..j+4]
    movq    %r9, %r8
    jmp     .Lvec1
.Ltail1:
    cmpq    %rax, %r8
    jge     .Lsweep2
    vmovsd    (%rdx,%r8,8), %xmm0
    vaddsd   8(%rdx,%r8,8), %xmm0, %xmm0
    vaddsd  16(%rdx,%r8,8), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%r8,8)
    incq    %r8
    jmp     .Ltail1

    # ---- sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----
.Lsweep2:
    xorl    %r8d, %r8d
.Lvec2:
    leaq    4(%r8), %r9
    cmpq    %rax, %r9                       # j+4 > m ?
    jg      .Ltail2
    vmovupd   (%rcx,%r8,8), %ymm0           # B[j+0..j+3]
    vmovupd  8(%rcx,%r8,8), %ymm1           # B[j+1..j+4]
    vmovupd 16(%rcx,%r8,8), %ymm2           # B[j+2..j+5]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdx,%r8,8)            # A[j+1..j+4]
    movq    %r9, %r8
    jmp     .Lvec2
.Ltail2:
    cmpq    %rax, %r8
    jge     .Lnext
    vmovsd    (%rcx,%r8,8), %xmm0
    vaddsd   8(%rcx,%r8,8), %xmm0, %xmm0
    vaddsd  16(%rcx,%r8,8), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdx,%r8,8)
    incq    %r8
    jmp     .Ltail2

.Lnext:
    decq    %rdi
    jnz     .Ltime_loop

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .p2align 3
.LCthird:
    .quad   0x3FD5555555555555              # double 1.0/3.0

    .section .note.GNU-stack,"",@progbits

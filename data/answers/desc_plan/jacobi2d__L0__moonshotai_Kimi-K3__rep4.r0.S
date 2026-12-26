    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
# void jacobi2d(long tsteps /*rdi*/, long n /*rsi*/, double *A /*rdx*/, double *B /*rcx*/)
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --- derived constants (n is dead after this) ---
    movq    %rsi, %r9
    shlq    $3, %r9                       # r9  = s  = 8*n (row stride, bytes)
    leaq    -16(%r9), %r15                # r15 = tb = 8*(n-2) (interior bytes/row)
    leaq    -32(%r15), %rbp               # rbp = vlimit = 8*(n-6) (signed)
    vbroadcastsd .LC0(%rip), %ymm15       # ymm15 = {0.2, 0.2, 0.2, 0.2}

    movq    %rdx, %rbx                    # rbx = S (source), starts as A
    movq    %rcx, %r12                    # r12 = D (dest),   starts as B

.Ltimeloop:                               # do { ... } while (--tsteps)
    movl    $2, %esi                      # two passes per time step
.Lpassloop:
    # row pointers for i = 1 (all point at column 1)
    leaq    8(%rbx), %rax                 # rax = U = &S[0][1]
    leaq    8(%rbx,%r9), %r10             # r10 = C = &S[1][1]
    leaq    (%r10,%r9), %r11              # r11 = W = &S[2][1]
    leaq    8(%r12,%r9), %r13             # r13 = O = &D[1][1]
    movq    %r15, %r14
    shrq    $3, %r14                      # r14 = n-2 rows (>= 1)

.Lrowloop:                                # do { ... } while (--r14)
    xorl    %r8d, %r8d                    # r8 = 8*(j-1) byte offset

.Lvecloop:                                # while (r8 <= vlimit) process 4 doubles
    cmpq    %rbp, %r8                     # signed: vlimit < 0 when n < 6
    jg      .Lscalarloop
    vmovupd (%r10,%r8), %ymm0             # center  S[i][j]
    vaddpd  -8(%r10,%r8), %ymm0, %ymm0    # + left  S[i][j-1]
    vaddpd  8(%r10,%r8), %ymm0, %ymm0     # + right S[i][j+1]
    vaddpd  (%r11,%r8), %ymm0, %ymm0      # + down  S[i+1][j]
    vaddpd  (%rax,%r8), %ymm0, %ymm0      # + up    S[i-1][j]
    vmulpd  %ymm15, %ymm0, %ymm0          # * 0.2
    vmovupd %ymm0, (%r13,%r8)             # D[i][j] = ...
    addq    $32, %r8
    jmp     .Lvecloop

.Lscalarloop:                             # while (r8 < tb) process 1 double
    cmpq    %r15, %r8
    jge     .Lrowend
    vmovsd  (%r10,%r8), %xmm0
    vaddsd  -8(%r10,%r8), %xmm0, %xmm0
    vaddsd  8(%r10,%r8), %xmm0, %xmm0
    vaddsd  (%r11,%r8), %xmm0, %xmm0
    vaddsd  (%rax,%r8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r8)
    addq    $8, %r8
    jmp     .Lscalarloop

.Lrowend:
    addq    %r9, %rax                     # advance all four row pointers
    addq    %r9, %r10                     # by one row (i++)
    addq    %r9, %r11
    addq    %r9, %r13
    decq    %r14
    jnz     .Lrowloop

    xchgq   %rbx, %r12                    # swap S <-> D (A->B, then B->A)
    decq    %rsi
    jnz     .Lpassloop

    decq    %rdi
    jnz     .Ltimeloop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# r8  = n-1  (exclusive upper bound of interior)
# r9  = n-2  (vector loop bound: process pairs (i,i+1) while i < n-2)
# r10 = t counter
# xmm15 = {3.0, 3.0}

jacobi1d:
    test    %rdi, %rdi
    jle     .Lret

    lea     -1(%rsi), %r8
    lea     -2(%rsi), %r9

    movabs  $0x4008000000000000, %rax   # bit pattern of 3.0
    movq    %rax, %xmm15
    unpcklpd %xmm15, %xmm15             # {3.0, 3.0}

    xor     %r10d, %r10d

.Lstep:
    # ---- Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----
    mov     $1, %eax
    cmp     %r9, %rax
    jge     .Ltail1
.Lvec1:
    movupd  -8(%rdx,%rax,8), %xmm0      # A[i-1], A[i]
    movupd  (%rdx,%rax,8),   %xmm1      # A[i],   A[i+1]
    movupd  8(%rdx,%rax,8),  %xmm2      # A[i+1], A[i+2]
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm15, %xmm0
    movupd  %xmm0, (%rcx,%rax,8)
    add     $2, %rax
    cmp     %r9, %rax
    jl      .Lvec1
.Ltail1:
    cmp     %r8, %rax
    jge     .Ldone1
    movsd   -8(%rdx,%rax,8), %xmm0
    addsd   (%rdx,%rax,8), %xmm0
    addsd   8(%rdx,%rax,8), %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
.Ldone1:

    # ---- Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----
    mov     $1, %eax
    cmp     %r9, %rax
    jge     .Ltail2
.Lvec2:
    movupd  -8(%rcx,%rax,8), %xmm0
    movupd  (%rcx,%rax,8),   %xmm1
    movupd  8(%rcx,%rax,8),  %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm15, %xmm0
    movupd  %xmm0, (%rdx,%rax,8)
    add     $2, %rax
    cmp     %r9, %rax
    jl      .Lvec2
.Ltail2:
    cmp     %r8, %rax
    jge     .Ldone2
    movsd   -8(%rcx,%rax,8), %xmm0
    addsd   (%rcx,%rax,8), %xmm0
    addsd   8(%rcx,%rax,8), %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
.Ldone2:

    inc     %r10
    cmp     %rdi, %r10
    jl      .Lstep

.Lret:
    ret

    .size  jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits

    .section .rodata
    .align 16
.Lconst_1_3:
    .double 1.0/3.0
    .double 1.0/3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    mov     %rdi, %r8            # %r8  = tsteps
    lea     -2(%rsi), %r9        # %r9  = n - 2 (num elements to update)
    mov     %rdx, %r10           # %r10 = A base
    mov     %rcx, %r11           # %r11 = B base
    movupd  .Lconst_1_3(%rip), %xmm7

.Louter:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2
    lea     8(%r10), %rax        # %rax = &A[1]
    lea     8(%r11), %rdx        # %rdx = &B[1]
    mov     %r9, %rcx            # %rcx = n-2

    mov     %rcx, %rsi
    shr     $1, %rsi             # (n-2) / 2 vector iterations

.Lvec1:
    movupd  -8(%rax), %xmm1      # A[i-1], A[i]
    movupd  (%rax), %xmm2        # A[i], A[i+1]
    movupd  8(%rax), %xmm3       # A[i+1], A[i+2]
    addsd   %xmm1, %xmm2, %xmm4  # A[i-1]+A[i], A[i]+A[i+1]
    addsd   %xmm3, %xmm4, %xmm4  # full sums
    mulsd   %xmm7, %xmm4, %xmm4  # / 3
    movupd  %xmm4, (%rdx)        # store to B[i], B[i+1]
    add     $16, %rax
    add     $16, %rdx
    dec     %rsi
    jnz     .Lvec1

    mov     %rcx, %rsi
    and     $1, %rsi             # remaining scalar elements

.Lscal1:
    movsd   -8(%rax), %xmm1
    movsd   (%rax), %xmm2
    movsd   8(%rax), %xmm3
    addsd   %xmm1, %xmm2, %xmm4
    addsd   %xmm3, %xmm4, %xmm4
    mulsd   %xmm7, %xmm4, %xmm4
    movsd   %xmm4, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %rsi
    jnz     .Lscal1

    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2
    lea     8(%r11), %rax        # %rax = &B[1]
    lea     8(%r10), %rdx        # %rdx = &A[1]
    mov     %r9, %rcx

    mov     %rcx, %rsi
    shr     $1, %rsi

.Lvec2:
    movupd  -8(%rax), %xmm1
    movupd  (%rax), %xmm2
    movupd  8(%rax), %xmm3
    addsd   %xmm1, %xmm2, %xmm4
    addsd   %xmm3, %xmm4, %xmm4
    mulsd   %xmm7, %xmm4, %xmm4
    movupd  %xmm4, (%rdx)
    add     $16, %rax
    add     $16, %rdx
    dec     %rsi
    jnz     .Lvec2

    mov     %rcx, %rsi
    and     $1, %rsi

.Lscal2:
    movsd   -8(%rax), %xmm1
    movsd   (%rax), %xmm2
    movsd   8(%rax), %xmm3
    addsd   %xmm1, %xmm2, %xmm4
    addsd   %xmm3, %xmm4, %xmm4
    mulsd   %xmm7, %xmm4, %xmm4
    movsd   %xmm4, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    dec     %rsi
    jnz     .Lscal2

    dec     %r8
    jnz     .Louter

    ret

    .size jacobi1d, .-jacobi1d

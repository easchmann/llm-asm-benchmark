    .text
    .globl  heat3d
    .type   heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # tsteps
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B

    # Compute N = n*n (for index strides)
    mov     %r13, %rax
    imul    %r13, %rax
    mov     %rax, %rbx          # N = n*n

    # n-1 (exclusive upper), n-2 (max index)
    lea     -1(%r13), %r9       # n-1
    lea     -2(%r13), %r10      # n-2

    # t loop
    xor     %r11d, %r11d        # t = 0
.Ltloop:
    cmp     %r12, %r11
    jge     .Ldone

    # ---- Phase 1: B = f(A) ----
    mov     $1, %r8             # i
.Li1:
    cmp     %r10, %r8
    jg      .Ldone_i1

    mov     $1, %rcx            # j
.Lj1:
    cmp     %r10, %rcx
    jg      .Ldone_j1

    # base index = (i*n + j)*n
    mov     %r8, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    imul    %r13, %rax

    # pointer A_base = A + 8*base
    lea     (%r14,%rax,8), %rdx
    # pointer B_base = B + 8*base
    lea     (%r15,%rax,8), %rsi

    mov     $1, %rdi            # k
.Lk1:
    cmp     %r10, %rdi
    jg      .Ldone_k1

    # compute A indices
    # A(i+1,j,k) offset = base + N
    mov     %rax, %rbp
    add     %rbx, %rbp          # + N
    lea     (%r14,%rbp,8), %rbp
    movsd   (%rbp,%rdi,8), %xmm0

    # A(i,j,k)
    movsd   (%rdx,%rdi,8), %xmm1

    # A(i-1,j,k) offset = base - N
    mov     %rax, %rbp
    sub     %rbx, %rbp
    lea     (%r14,%rbp,8), %rbp
    movsd   (%rbp,%rdi,8), %xmm2

    # A(i,j+1,k) offset = base + n
    mov     %rax, %rbp
    add     %r13, %rbp
    lea     (%r14,%rbp,8), %rbp
    movsd   (%rbp,%rdi,8), %xmm3

    # A(i,j-1,k) offset = base - n
    mov     %rax, %rbp
    sub     %r13, %rbp
    lea     (%r14,%rbp,8), %rbp
    movsd   (%rbp,%rdi,8), %xmm4

    # A(i,j,k+1) offset = base + 1
    lea     (%rdx,%rdi,8), %rbp
    movsd   8(%rbp), %xmm5

    # A(i,j,k-1) offset = base - 1
    movsd   -8(%rbp), %xmm6

    # compute: 0.125*(A(i+1)-2*A0+A(i-1))
    movsd   %xmm0, %xmm7
    subsd   %xmm1, %xmm7          # (A(i+1)-A0)
    subsd   %xmm1, %xmm7          # (A(i+1)-2*A0)
    addsd   %xmm2, %xmm7          # +A(i-1)
    mulsd   .LC0(%rip), %xmm7

    # 0.125*(A(j+1)-2*A0+A(j-1))
    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    subsd   %xmm1, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   .LC0(%rip), %xmm8

    # 0.125*(A(k+1)-2*A0+A(k-1))
    movsd   %xmm5, %xmm9
    subsd   %xmm1, %xmm9
    subsd   %xmm1, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   .LC0(%rip), %xmm9

    # sum + A0
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7
    addsd   %xmm1, %xmm7

    # store B
    movsd   %xmm7, (%rsi,%rdi,8)

    inc     %rdi
    jmp     .Lk1

.Ldone_k1:
    inc     %rcx
    jmp     .Lj1

.Ldone_j1:
    inc     %r8
    jmp     .Li1

.Ldone_i1:

    # ---- Phase 2: A = f(B) ----
    mov     $1, %r8
.Li2:
    cmp     %r10, %r8
    jg      .Ldone_i2

    mov     $1, %rcx
.Lj2:
    cmp     %r10, %rcx
    jg      .Ldone_j2

    mov     %r8, %rax
    imul    %r13, %rax
    add     %rcx, %rax
    imul    %r13, %rax

    lea     (%r14,%rax,8), %rdx   # A_ptr
    lea     (%r15,%rax,8), %rsi   # B_ptr

    mov     $1, %rdi
.Lk2:
    cmp     %r10, %rdi
    jg      .Ldone_k2

    # B(i+1,j,k)
    mov     %rax, %rbp
    add     %rbx, %rbp
    lea     (%r15,%rbp,8), %rbp
    movsd   (%rbp,%rdi,8), %xmm0

    # B(i,j,k)
    movsd   (%rsi,%rdi,8), %xmm1

    # B(i-1,j,k)
    mov     %rax, %rbp
    sub     %rbx, %rbp
    lea     (%r15,%rbp,8), %rbp
    movsd   (%rbp,%rdi,8), %xmm2

    # B(i,j+1,k)
    mov     %rax, %rbp
    add     %r13, %rbp
    lea     (%r15,%rbp,8), %rbp
    movsd   (%rbp,%rdi,8), %xmm3

    # B(i,j-1,k)
    mov     %rax, %rbp
    sub     %r13, %rbp
    lea     (%r15,%rbp,8), %rbp
    movsd   (%rbp,%rdi,8), %xmm4

    # B(i,j,k+1)
    lea     (%rsi,%rdi,8), %rbp
    movsd   8(%rbp), %xmm5

    # B(i,j,k-1)
    movsd   -8(%rbp), %xmm6

    # same computation
    movsd   %xmm0, %xmm7
    subsd   %xmm1, %xmm7
    subsd   %xmm1, %xmm7
    addsd   %xmm2, %xmm7
    mulsd   .LC0(%rip), %xmm7

    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    subsd   %xmm1, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   .LC0(%rip), %xmm8

    movsd   %xmm5, %xmm9
    subsd   %xmm1, %xmm9
    subsd   %xmm1, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   .LC0(%rip), %xmm9

    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7
    addsd   %xmm1, %xmm7

    movsd   %xmm7, (%rdx,%rdi,8)

    inc     %rdi
    jmp     .Lk2

.Ldone_k2:
    inc     %rcx
    jmp     .Lj2

.Ldone_j2:
    inc     %r8
    jmp     .Li2

.Ldone_i2:

    inc     %r11
    jmp     .Ltloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.LC0:
    .double 0.125

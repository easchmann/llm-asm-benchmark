    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15        # tsteps
    mov     %rsi, %r14        # n
    mov     %rdx, %r13        # A
    mov     %rcx, %r12        # B

    # Load 0.2 into xmm15
    movsd   .L0_2(%rip), %xmm15

    # Compute n-2 and n-1 once
    lea     -2(%r14), %rbx    # n-2 (max row/col index)
    lea     -1(%r14), %rbp    # n-1

    # Outer time loop
    xor     %r11, %r11        # t = 0
.Ltime_loop:
    cmp     %r15, %r11
    jge     .Ltime_done

    # Phase 1: B = stencil(A)
    # i from 1 to n-2
    mov     $1, %r8           # i = 1
.Lrow_B:
    cmp     %rbx, %r8
    jg      .Lrow_B_done

    # Compute row pointers
    imul    %r14, %r8, %rax   # i*n
    lea     (%r13,%rax,8), %r9   # A row i
    lea     (%r12,%rax,8), %r10  # B row i

    # A row i-1 and i+1 pointers (computed once per row)
    lea     -1(%r8), %rcx
    imul    %r14, %rcx
    lea     (%r13,%rcx,8), %rsi # A row i-1

    lea     1(%r8), %rcx
    imul    %r14, %rcx
    lea     (%r13,%rcx,8), %rdx # A row i+1

    # j from 1 to n-2
    mov     $1, %rsi           # j = 1 (reuse rsi)
.Lcol_B:
    cmp     %rbx, %rsi
    jg      .Lcol_B_done

    # Load stencil values
    movsd   (%r9,%rsi,8), %xmm0     # A[i][j]
    movsd   -8(%r9,%rsi,8), %xmm1   # A[i][j-1]
    movsd   8(%r9,%rsi,8), %xmm2    # A[i][j+1]
    movsd   (%rdx,%rsi,8), %xmm3    # A[i+1][j]
    movsd   (%rsi,%rsi,8), %xmm4    # placeholder - will fix below
    # Actually load A[i-1][j] correctly
    mov     %rsi, %rax
    imul    %r14, %rax
    lea     (%r13,%rax,8), %rdi
    movsd   (%rdi), %xmm4

    # Sum and scale
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    # Store to B[i][j]
    movsd   %xmm0, (%r10,%rsi,8)

    inc     %rsi
    jmp     .Lcol_B
.Lcol_B_done:

    inc     %r8
    jmp     .Lrow_B
.Lrow_B_done:

    # Phase 2: A = stencil(B)
    # i from 1 to n-2
    mov     $1, %r8           # i = 1
.Lrow_A:
    cmp     %rbx, %r8
    jg      .Lrow_A_done

    # Compute row pointers
    imul    %r14, %r8, %rax   # i*n
    lea     (%r12,%rax,8), %r9   # B row i
    lea     (%r13,%rax,8), %r10  # A row i

    # B row i-1 and i+1 pointers
    lea     -1(%r8), %rcx
    imul    %r14, %rcx
    lea     (%r12,%rcx,8), %rsi # B row i-1

    lea     1(%r8), %rcx
    imul    %r14, %rcx
    lea     (%r12,%rcx,8), %rdx # B row i+1

    # j from 1 to n-2
    mov     $1, %rsi
.Lcol_A:
    cmp     %rbx, %rsi
    jg      .Lcol_A_done

    # Load stencil values
    movsd   (%r9,%rsi,8), %xmm0     # B[i][j]
    movsd   -8(%r9,%rsi,8), %xmm1   # B[i][j-1]
    movsd   8(%r9,%rsi,8), %xmm2    # B[i][j+1]
    movsd   (%rdx,%rsi,8), %xmm3    # B[i+1][j]
    # Load B[i-1][j] properly
    mov     %rsi, %rax
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rdi
    movsd   (%rdi), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0

    movsd   %xmm0, (%r10,%rsi,8)

    inc     %rsi
    jmp     .Lcol_A
.Lcol_A_done:

    inc     %r8
    jmp     .Lrow_A
.Lrow_A_done:

    inc     %r11
    jmp     .Ltime_loop
.Ltime_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 8
.L0_2:
    .double 0.2

    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # Keep stack aligned

    # Save parameters
    mov     %rdi, %r15        # tsteps
    mov     %rsi, %r14        # n
    mov     %rdx, %r13        # A
    mov     %rcx, %r12        # B

    # Constants
    movsd   .L0_2(%rip), %xmm15    # 0.2 constant

    # Loop over time steps
    xor     %rbx, %rbx        # t = 0
.Ltime_loop:
    cmp     %r15, %rbx
    jge     .Ltime_done

    # First phase: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # Loop over rows i = 1 to n-2
    mov     $1, %r8           # i = 1
.Lrow_loop_B:
    lea     -1(%r14), %rax    # n-1
    cmp     %rax, %r8
    jge     .Lrow_loop_B_done

    # Pointer setup for row i
    imul    %r14, %r8, %r9    # i*n
    lea     (%r13,%r9,8), %r10 # A row i start
    lea     (%r12,%r9,8), %r11 # B row i start

    # Loop over columns j = 1 to n-2
    mov     $1, %rcx          # j = 1
.Lcol_loop_B:
    lea     -1(%r14), %rax    # n-1
    cmp     %rax, %rcx
    jge     .Lcol_loop_B_done

    # Compute B[i][j]
    # Load stencil values
    movsd   (%r10,%rcx,8), %xmm0     # A[i][j]
    movsd   -8(%r10,%rcx,8), %xmm1   # A[i][j-1]
    movsd   8(%r10,%rcx,8), %xmm2    # A[i][j+1]
    movsd   (%r10,%rcx,8), %xmm3     # will be A[i+1][j]
    movsd   (%r10,%rcx,8), %xmm4     # will be A[i-1][j]

    # Load A[i+1][j] and A[i-1][j]
    mov     %r8, %rax
    inc     %rax              # i+1
    imul    %r14, %rax
    lea     (%r13,%rax,8), %rdx
    movsd   (%rdx,%rcx,8), %xmm3

    mov     %r8, %rax
    dec     %rax              # i-1
    imul    %r14, %rax
    lea     (%r13,%rax,8), %rdx
    movsd   (%rdx,%rcx,8), %xmm4

    # Sum them up
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0     # * 0.2

    # Store to B[i][j]
    movsd   %xmm0, (%r11,%rcx,8)

    inc     %rcx              # j++
    jmp     .Lcol_loop_B
.Lcol_loop_B_done:

    inc     %r8               # i++
    jmp     .Lrow_loop_B
.Lrow_loop_B_done:

    # Second phase: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # Loop over rows i = 1 to n-2
    mov     $1, %r8           # i = 1
.Lrow_loop_A:
    lea     -1(%r14), %rax    # n-1
    cmp     %rax, %r8
    jge     .Lrow_loop_A_done

    # Pointer setup for row i
    imul    %r14, %r8, %r9    # i*n
    lea     (%r12,%r9,8), %r10 # B row i start
    lea     (%r13,%r9,8), %r11 # A row i start

    # Loop over columns j = 1 to n-2
    mov     $1, %rcx          # j = 1
.Lcol_loop_A:
    lea     -1(%r14), %rax    # n-1
    cmp     %rax, %rcx
    jge     .Lcol_loop_A_done

    # Compute A[i][j]
    movsd   (%r10,%rcx,8), %xmm0     # B[i][j]
    movsd   -8(%r10,%rcx,8), %xmm1   # B[i][j-1]
    movsd   8(%r10,%rcx,8), %xmm2    # B[i][j+1]
    movsd   (%r10,%rcx,8), %xmm3     # will be B[i+1][j]
    movsd   (%r10,%rcx,8), %xmm4     # will be B[i-1][j]

    # Load B[i+1][j] and B[i-1][j]
    mov     %r8, %rax
    inc     %rax              # i+1
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rdx
    movsd   (%rdx,%rcx,8), %xmm3

    mov     %r8, %rax
    dec     %rax              # i-1
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rdx
    movsd   (%rdx,%rcx,8), %xmm4

    # Sum them up
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm15, %xmm0     # * 0.2

    # Store to A[i][j]
    movsd   %xmm0, (%r11,%rcx,8)

    inc     %rcx              # j++
    jmp     .Lcol_loop_A
.Lcol_loop_A_done:

    inc     %r8               # i++
    jmp     .Lrow_loop_A
.Lrow_loop_A_done:

    inc     %rbx              # t++
    jmp     .Ltime_loop
.Ltime_done:

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.L0_2:
    .double 0.2

    .text
    .globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Arguments:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

mvt:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp           # align stack and provide temp storage

    # Save parameters
    mov    %rdi, %r12         # n
    mov    %rsi, %r13         # x1
    mov    %rdx, %r14         # x2
    mov    %rcx, %r15         # y_1
    mov    %r8, %rbx          # y_2
    mov    %r9, -8(%rbp)      # A (save in stack)

    # Check for n == 0 (not expected per spec, but safe)
    test   %r12, %r12
    jle    .Ldone

    # Loop over rows i = 0 .. n-1 for x1 update
    xor    %r10d, %r10d       # i = 0
    .Lrow_loop:
        # Compute x1[i] = x1[i] + sum_j A[i][j] * y_1[j]
        vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

        # Row pointer = A + i*n
        mov    %r10, %rax
        imul   %r12, %rax
        mov    -8(%rbp), %r11
        lea    (%r11, %rax, 8), %r11  # r11 = &A[i][0]

        # Column loop j = 0 .. n-1 (process 4 doubles at a time)
        xor    %ecx, %ecx       # j = 0
        mov    %r12, %r9        # j limit = n

        # Check if we can do 4-wide processing
        mov    %r12, %rax
        and    $3, %rax
        mov    %rax, -16(%rbp)   # store remainder (n % 4)

        mov    %r12, %rax
        shr    $2, %rax         # number of 4-element chunks
        mov    %rax, %r8        # r8 = floor(n/4)

        # Scalar loop for any remaining elements
        test   %r8, %r8
        jz     .Lscalar_loop

        # Vectorized loop for 4 elements at a time
        .Lvec_loop:
            # Load 4 y_1[j..j+3]
            vmovupd (%r15, %rcx, 8), %ymm1
            # Load 4 A[i][j..j+3]
            vmovupd (%r11, %rcx, 8), %ymm2
            vfmadd231pd %ymm2, %ymm1, %ymm0
            add    $4, %rcx
            dec    %r8
            jnz    .Lvec_loop

        # Handle remainder (n % 4)
        mov    -16(%rbp), %rax
        test   %rax, %rax
        jz     .Lrow_done

        .Lscalar_loop:
            # Process scalar elements
            movsd  (%r15, %rcx, 8), %xmm1
            mulsd  (%r11, %rcx, 8), %xmm1
            vaddsd %xmm1, %xmm0, %xmm0
            inc    %rcx
            cmp    %r12, %rcx
            jl     .Lscalar_loop

        .Lrow_done:
        # Horizontal sum of ymm0 -> xmm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd %xmm0, %xmm1, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd %xmm1, %xmm0, %xmm0

        # Add to x1[i]
        addsd  (%r13, %r10, 8), %xmm0
        movsd  %xmm0, (%r13, %r10, 8)

        inc    %r10
        cmp    %r12, %r10
        jl     .Lrow_loop

    # Now column loop for x2
    xor    %r10d, %r10d       # i = 0
    .Lcol_loop:
        # Compute x2[i] = x2[i] + sum_j A[j][i] * y_2[j]
        vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

        # Column i: iterate over j
        xor    %ecx, %ecx       # j = 0

        # Check 4-wide processing
        mov    %r12, %rax
        and    $3, %rax
        mov    %rax, -16(%rbp)   # remainder

        mov    %r12, %rax
        shr    $2, %rax
        mov    %rax, %r8

        test   %r8, %r8
        jz     .Lcol_scalar

        .Lcol_vec:
            # A[j*n + i]  (column access)
            mov    %rcx, %rax
            imul   %r12, %rax
            lea    (%rax, %r10, 1), %rax
            mov    -8(%rbp), %r11
            lea    (%r11, %rax, 8), %r11  # &A[j][i]

            # Load 4 elements from column i (A[j..j+3][i])
            vmovupd (%r11), %ymm2

            # y_2[j..j+3]
            vmovupd (%rbx, %rcx, 8), %ymm1
            vfmadd231pd %ymm2, %ymm1, %ymm0
            add    $4, %rcx
            dec    %r8
            jnz    .Lcol_vec

        mov    -16(%rbp), %rax
        test   %rax, %rax
        jz     .Lcol_done

        .Lcol_scalar:
            mov    %rcx, %rax
            imul   %r12, %rax
            add    %r10, %rax
            mov    -8(%rbp), %r11
            lea    (%r11, %rax, 8), %r11
            movsd  (%rbx, %rcx, 8), %xmm1
            mulsd  (%r11), %xmm1
            vaddsd %xmm1, %xmm0, %xmm0
            inc    %rcx
            cmp    %r12, %rcx
            jl     .Lcol_scalar

        .Lcol_done:
        # Horizontal sum
        vextractf128 $1, %ymm0, %xmm1
        vaddpd %xmm0, %xmm1, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd %xmm1, %xmm0, %xmm0

        addsd  (%r14, %r10, 8), %xmm0
        movsd  %xmm0, (%r14, %r10, 8)

        inc    %r10
        cmp    %r12, %r10
        jl     .Lcol_loop

.Ldone:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

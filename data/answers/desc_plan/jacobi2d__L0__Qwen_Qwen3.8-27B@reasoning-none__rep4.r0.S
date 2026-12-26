    .text
    .globl jacobi2d
    .p2align 4
    .lcomm __const_jacobi_02, 32

jacobi2d:
    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r13       # tsteps
    mov    %rsi, %r12       # n
    mov    %rdx, %rbp       # A
    mov    %rcx, %rbx       # B

    # row_stride = n*8
    mov    %r12, %r14
    sal    $3, %r14

    # Initialize 0.2 constant (4 x double 0.2 = 0x3FCA555555555555)
    movabs $0x3FCA555555555555, %r15
    movq   %r15, __const_jacobi_02(%rip)
    movq   %r15, __const_jacobi_02+8(%rip)
    movq   %r15, __const_jacobi_02+16(%rip)
    movq   %r15, __const_jacobi_02+24(%rip)

    test   %r13, %r13
    je     .Ldone

    # r11 = n - 1 (upper bound for i loop: i < r11, i.e., i <= n-2)
    lea    -1(%r12), %r11

    .Ltime_loop:
    # ===== Sweep 1: A -> B =====
    mov    $1, %r8          # i = 1

    .Lsweep1_i:
        # r8 = i
        # A_row_prev = rbp + (i-1)*r14
        # A_row_curr = rbp + i*r14
        # A_row_next = rbp + (i+1)*r14
        # B_row_curr = rbx + i*r14

        # Compute A_row_curr = rbp + r8*r14
        imul   %r14, %r8, %r9        # r9 = i * r14 (temp, clobbers r9)
        lea    (%rbp, %r9), %r10     # r10 = A_row_curr
        lea    -%r14(%r10), %rax     # rax = A_row_prev
        lea    %r14(%r10), %rcx      # rcx = A_row_next

        # B_row_curr = rbx + i*r14. r9 was i*r14 but got clobbered? No, r9 = i*r14.
        # Wait, I used r9 for i*r14. Let me save it.
        # Actually r9 still has i*r14 from the imul.
        lea    (%rbx, %r9), %r11     # r11 = B_row_curr

        # j loop: j from 1 to n-2
        # Vector loop: j from 1, while j <= n-5 (i.e., n-2 - j >= 3)
        # n-5 in a register:
        mov    %r12, %r15
        sub    $5, %r15              # r15 = n - 5

        mov    $1, %rdx              # rdx = j
        lea    -8(%r10), %rsi        # rsi = A_row_curr - 8 = A[i*n + j=1 - 1] = A[i*n + 0]
                                     # For j=1, left neighbor starts at column 0
                                     # Actually for general j, left = A_row_curr + (j-1)*8
                                     # For j=1: A_row_curr + 0 = A_row_curr
                                     # Hmm, let me think in terms of base + j*8

        # Let me use: for element at column j, 
        #   center addr = A_row_curr + j*8
        #   left addr   = A_row_curr + (j-1)*8
        #   right addr  = A_row_curr + (j+1)*8
        #   prev addr   = A_row_prev + j*8
        #   next addr   = A_row_next + j*8
        #   dest addr   = B_row_curr + j*8

        # For vector of 4 starting at j:
        #   center: A_row_curr + j*8 ... +4*8-1
        #   left:   A_row_curr + (j-1)*8 ... +4*8-1
        #   right:  A_row_curr + (j+1)*8 ... +4*8-1
        #   prev:   A_row_prev + j*8 ... +4*8-1
        #   next:   A_row_next + j*8 ... +4*8-1
        #   dest:   B_row_curr + j*8 ... +4*8-1

        # j starts at 1. j*8 = 8. So center starts at A_row_curr + 8.
        # left starts at A_row_curr + 0.
        # right starts at A_row_curr + 16.

        mov    $1, %rdx              # rdx = j = 1

        .Lsweep1_vec:
            # rdx = j
            # Check if j <= n-5 for vector (need 4 elements: j, j+1, j+2, j+3 all <= n-2)
            # j+3 <= n-2  =>  j <= n-5
            cmp    %r15, %rdx
            ja     .Lsweep1_scalar   # if j > n-5, go to scalar

            # center = A_row_curr + j*8
            lea    (%r10, %rdx, 8), %rax       # rax = A_row_curr + j*8
            # left = A_row_curr + (j-1)*8 = rax - 8
            # right = A_row_curr + (j+1)*8 = rax + 8
            # prev = A_row_prev + j*8
            lea    (%rax, -%r14), %rsi         # rsi = A_row_prev + j*8  (since r10 - r14 = A_row_prev)
            # Wait: rax = r10 + rdx*8. rsi = r10 - r14 + rdx*8. Yes.
            # next = A_row_next + j*8 = r10 + r14 + rdx*8
            lea    (%rax, %r14), %rcx          # rcx = A_row_next + j*8

            # Load
            vmovupd (%rax), %ymm0               # center
            vmovupd -8(%rax), %ymm1             # left
            vmovupd 8(%rax), %ymm2              # right
            vmovupd (%rsi), %ymm3               # prev
            vmovupd (%rcx), %ymm4               # next

            # Sum
            vaddpd %ymm1, %ymm0, %ymm0
            vaddpd %ymm2, %ymm0, %ymm0
            vaddpd %ymm3, %ymm0, %ymm0
            vaddpd %ymm4, %ymm0, %ymm0

            # Multiply by 0.2
            vmulpd __const_jacobi_02(%rip), %ymm0, %ymm0

            # Store to B_row_curr + j*8
            lea    (%r11, %rdx, 8), %rax
            vmovupd %ymm0, (%rax)

            # j += 4
            add    $4, %rdx
            jmp    .Lsweep1_vec

        .Lsweep1_scalar:
            # Process remaining scalar elements: j = rdx to n-2
            # n-2 = r11 - 1... wait r11 = n-1. So n-2 = r11 - 1.
            # Loop while rdx < n-1, i.e., rdx <= n-2
            # Upper bound for j: n-2. Loop condition: rdx < n-1

        .Lsweep1_scalar_loop:
            cmp    %r11, %rdx
            ja     .Lsweep1_next_i   # if j >= n-1, done with this row

            # j = rdx
            # center = A_row_curr + j*8
            lea    (%r10, %rdx, 8), %rax
            # left = rax - 8, right = rax + 8
            # prev = A_row_prev + j*8 = rax - r14
            # next = A_row_next + j*8 = rax + r14

            # Load 5 doubles and sum
            movsd  (%rax), %xmm0
            addsd  -8(%rax), %xmm0
            addsd  8(%rax), %xmm0
            addsd  -%r14(%rax), %xmm0
            addsd  %r14(%rax), %xmm0

            # Multiply by 0.2
            movsd  __const_jacobi_02(%rip), %xmm1
            mulsd  %xmm1, %xmm0

            # Store
            lea    (%r11, %rdx, 8), %rax
            movsd  %xmm0, (%rax)

            add    $1, %rdx
            jmp    .Lsweep1_scalar_loop

        .Lsweep1_next_i:
            add    $1, %r8
            cmp    %r11, %r8
            jb     .Lsweep1_i

    # ===== Sweep 2: B -> A =====
    mov    $1, %r8          # i = 1

    .Lsweep2_i:
        # B_row_prev = rbx + (i-1)*r14
        # B_row_curr = rbx + i*r14
        # B_row_next = rbx + (i+1)*r14
        # A_row_curr = rbp + i*r14

        imul   %r14, %r8, %r9        # r9 = i * r14
        lea    (%rbx, %r9), %r10     # r10 = B_row_curr
        lea    -%r14(%r10), %rax     # rax = B_row_prev
        lea    %r14(%r10), %rcx      # rcx = B_row_next
        lea    (%rbp, %r9), %r11     # r11 = A_row_curr

        mov    %r12, %r15
        sub    $5, %r15              # n - 5

        mov    $1, %rdx              # j = 1

        .Lsweep2_vec:
            cmp    %r15, %rdx
            ja     .Lsweep2_scalar

            lea    (%r10, %rdx, 8), %rax       # rax = B_row_curr + j*8
            lea    (%rax, -%r14), %rsi         # rsi = B_row_prev + j*8
            lea    (%rax, %r14), %rcx          # rcx = B_row_next + j*8

            vmovupd (%rax), %ymm0
            vmovupd -8(%rax), %ymm1
            vmovupd 8(%rax), %ymm2
            vmovupd (%rsi), %ymm3
            vmovupd (%rcx), %ymm4

            vaddpd %ymm1, %ymm0, %ymm0
            vaddpd %ymm2, %ymm0, %ymm0
            vaddpd %ymm3, %ymm0, %ymm0
            vaddpd %ymm4, %ymm0, %ymm0

            vmulpd __const_jacobi_02(%rip), %ymm0, %ymm0

            lea    (%r11, %rdx, 8), %rax
            vmovupd %ymm0, (%rax)

            add    $4, %rdx
            jmp    .Lsweep2_vec

        .Lsweep2_scalar:
        .Lsweep2_scalar_loop:
            cmp    %r11, %rdx
            ja     .Lsweep2_next_i

            lea    (%r10, %rdx, 8), %rax
            movsd  (%rax), %xmm0
            addsd  -8(%rax), %xmm0
            addsd  8(%rax), %xmm0
            addsd  -%r14(%rax), %xmm0
            addsd  %r14(%rax), %xmm0

            movsd  __const_jacobi_02(%rip), %xmm1
            mulsd  %xmm1, %xmm0

            lea    (%r11, %rdx, 8), %rax
            movsd  %xmm0, (%rax)

            add    $1, %rdx
            jmp    .Lsweep2_scalar_loop

        .Lsweep2_next_i:
            add    $1, %r8
            cmp    %r11, %r8
            jb     .Lsweep2_i

    # Next time step
    dec    %r13
    jg     .Ltime_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

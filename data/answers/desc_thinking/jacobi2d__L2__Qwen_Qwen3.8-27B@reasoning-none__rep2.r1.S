.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # rsp is now aligned to 16 bytes (7 pushes * 8 = 56, 56 % 16 = 8, so rsp % 16 = 8 before first push? 
    # Actually let's just align: after 7 pushes from 16-aligned rsp, rsp is at original-56, which is 16-aligned since 56 is multiple of 8 but not 16... 
    # Let's just use subq $16, %rsp for alignment if needed, or just work with it.
    # For scalar doubles, alignment isn't critical for correctness, only performance.
    # Let's store the constant 0.2 at -8(%rsp). After 7 pushes, rsp points to the last pushed value (r15).
    # So -8(%rsp) would be below r15, which is fine. Actually, we want to store AT the current rsp or below.
    # Let's just subtract 16 to get a clean aligned scratch space.
    subq    $16, %rsp
    # Now rsp is 16-aligned (assuming it was before the function prologue).
    # Store 0.2 at (%rsp)
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, (%rsp)          # 0.2 at (%rsp)

    # Save arguments
    movq    %rdi, %r15            # tsteps
    movq    %rsi, %r14            # n
    movq    %rdx, %r12            # A
    movq    %rcx, %r13            # B

    # Precompute n*8 (byte stride per row)
    movq    %r14, %rbx
    salq    $3, %rbx              # rbx = n * 8

L_outer_loop:
    cmpq    $0, %r15
    je      L_done

    # Phase 1: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
    # i from 1 to n-2
    movq    $1, %r11

L_i_loop_phase1:
    # Check i < n-1 (i.e., i <= n-2)
    leaq    -1(%r14), %r8
    cmpq    %r8, %r11
    jge     L_phase1_done

    # For each i, process row i
    # Compute row offset in bytes: i * n * 8
    movq    %r11, %rax
    imulq   %r14, %rax
    salq    $3, %rax              # rax = i * n * 8 (row offset in bytes)

    # j from 1 to n-2
    movq    $1, %r10

L_j_loop_phase1:
    # Check j < n-1
    leaq    -1(%r14), %r8
    cmpq    %r8, %r10
    jge     L_j_loop_phase1_done

    # Compute offset for A[i,j]
    # offset = i*n*8 + j*8 = rax + j*8
    leaq    (%rax, %r10, 8), %r9  # r9 = offset for (i,j)

    # Load the 5 A values
    # A[i,j]
    movsd   (%r12, %r9, 1), %xmm0
    # A[i,j-1]
    leaq    -8(%r9), %r8
    movsd   (%r12, %r8, 1), %xmm1
    # A[i,j+1]
    leaq    8(%r9), %r8
    movsd   (%r12, %r8, 1), %xmm2
    # A[i+1,j]
    leaq    (%r9, %rbx, 1), %r8
    movsd   (%r12, %r8, 1), %xmm3
    # A[i-1,j]
    leaq    -%rbx(%r9), %r8
    movsd   (%r12, %r8, 1), %xmm4

    # Sum them
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   (%rsp), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to B[i,j]
    movsd   %xmm0, (%r13, %r9, 1)

    # Next j
    incq    %r10
    jmp     L_j_loop_phase1

L_j_loop_phase1_done:
    # Next i
    incq    %r11
    jmp     L_i_loop_phase1

L_phase1_done:
    # Phase 2: A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
    movq    $1, %r11

L_i_loop_phase2:
    # Check i < n-1
    leaq    -1(%r14), %r8
    cmpq    %r8, %r11
    jge     L_phase2_done

    # Compute row offset in bytes: i * n * 8
    movq    %r11, %rax
    imulq   %r14, %rax
    salq    $3, %rax              # rax = i * n * 8

    # j from 1 to n-2
    movq    $1, %r10

L_j_loop_phase2:
    # Check j < n-1
    leaq    -1(%r14), %r8
    cmpq    %r8, %r10
    jge     L_j_loop_phase2_done

    # Compute offset for B[i,j]
    leaq    (%rax, %r10, 8), %r9  # r9 = offset for (i,j)

    # Load the 5 B values
    # B[i,j]
    movsd   (%r13, %r9, 1), %xmm0
    # B[i,j-1]
    leaq    -8(%r9), %r8
    movsd   (%r13, %r8, 1), %xmm1
    # B[i,j+1]
    leaq    8(%r9), %r8
    movsd   (%r13, %r8, 1), %xmm2
    # B[i+1,j]
    leaq    (%r9, %rbx, 1), %r8
    movsd   (%r13, %r8, 1), %xmm3
    # B[i-1,j]
    leaq    -%rbx(%r9), %r8
    movsd   (%r13, %r8, 1), %xmm4

    # Sum them
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   (%rsp), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to A[i,j]
    movsd   %xmm0, (%r12, %r9, 1)

    # Next j
    incq    %r10
    jmp     L_j_loop_phase2

L_j_loop_phase2_done:
    # Next i
    incq    %r11
    jmp     L_i_loop_phase2

L_phase2_done:
    # Decrement tsteps
    decq    %r15
    jmp     L_outer_loop

L_done:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d

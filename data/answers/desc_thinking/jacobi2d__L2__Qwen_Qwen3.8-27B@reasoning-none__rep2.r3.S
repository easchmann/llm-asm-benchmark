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
    subq    $16, %rsp  # align to 16 bytes (after 6 pushes: 48 bytes, 48%16=0, so already aligned; but keep for safety)
    
    # Store constant 0.2 at (%rsp)
    movabsq $0x3FC999999999999A, %rax
    movq    %rax, (%rsp)
    
    # Save arguments
    movq    %rdi, %r15            # tsteps
    movq    %rsi, %r14            # n
    movq    %rdx, %r12            # A
    movq    %rcx, %r13            # B
    
    # Precompute n*8 (byte stride per row)
    movq    %r14, %rbx
    salq    $3, %rbx              # rbx = n * 8
    
    # Precompute n-1 for bounds checking
    leaq    -1(%r14), %r11        # r11 = n - 1

L_outer_loop:
    cmpq    $0, %r15
    je      L_done

    # Phase 1: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
    # i from 1 to n-2
    movq    $1, %r8

L_i_loop_phase1:
    cmpq    %r11, %r8
    jge     L_phase1_done

    # Compute row offset in bytes: i * n * 8
    movq    %r8, %rax
    imulq   %r14, %rax
    salq    $3, %rax              # rax = i * n * 8 (row offset in bytes)

    # j from 1 to n-2
    movq    $1, %r9

L_j_loop_phase1:
    cmpq    %r11, %r9
    jge     L_j_loop_phase1_done

    # Compute offset for A[i,j]
    leaq    (%rax, %r9, 8), %r10 # r10 = offset for (i,j)

    # Load the 5 A values
    # A[i,j]
    movsd   (%r12, %r10, 1), %xmm0
    # A[i,j-1]
    leaq    -8(%r10), %rcx
    movsd   (%r12, %rcx, 1), %xmm1
    # A[i,j+1]
    leaq    8(%r10), %rcx
    movsd   (%r12, %rcx, 1), %xmm2
    # A[i+1,j]
    leaq    (%r10, %rbx, 1), %rcx
    movsd   (%r12, %rcx, 1), %xmm3
    # A[i-1,j]
    leaq    -%rbx(%r10), %rcx
    movsd   (%r12, %rcx, 1), %xmm4

    # Sum them
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   (%rsp), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to B[i,j]
    movsd   %xmm0, (%r13, %r10, 1)

    # Next j
    incq    %r9
    jmp     L_j_loop_phase1

L_j_loop_phase1_done:
    # Next i
    incq    %r8
    jmp     L_i_loop_phase1

L_phase1_done:
    # Phase 2: A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])
    movq    $1, %r8

L_i_loop_phase2:
    cmpq    %r11, %r8
    jge     L_phase2_done

    # Compute row offset in bytes: i * n * 8
    movq    %r8, %rax
    imulq   %r14, %rax
    salq    $3, %rax              # rax = i * n * 8

    # j from 1 to n-2
    movq    $1, %r9

L_j_loop_phase2:
    cmpq    %r11, %r9
    jge     L_j_loop_phase2_done

    # Compute offset for B[i,j]
    leaq    (%rax, %r9, 8), %r10  # r10 = offset for (i,j)

    # Load the 5 B values
    # B[i,j]
    movsd   (%r13, %r10, 1), %xmm0
    # B[i,j-1]
    leaq    -8(%r10), %rcx
    movsd   (%r13, %rcx, 1), %xmm1
    # B[i,j+1]
    leaq    8(%r10), %rcx
    movsd   (%r13, %rcx, 1), %xmm2
    # B[i+1,j]
    leaq    (%r10, %rbx, 1), %rcx
    movsd   (%r13, %rcx, 1), %xmm3
    # B[i-1,j]
    leaq    -%rbx(%r10), %rcx
    movsd   (%r13, %rcx, 1), %xmm4

    # Sum them
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   (%rsp), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to A[i,j]
    movsd   %xmm0, (%r12, %r10, 1)

    # Next j
    incq    %r9
    jmp     L_j_loop_phase2

L_j_loop_phase2_done:
    # Next i
    incq    %r8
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

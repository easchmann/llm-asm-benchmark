    .text
    .globl  jacobi2d

    # Constant
    .section .rodata
.LC0:
    .double 0.2

    .text

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rsp, %rbp

    # Save n and compute row_bytes = n*8
    movq    %rsi, %rbx          # rbx = n
    imulq   $8, %rbx, %r10      # r10 = n*8 (row bytes)

    # Load 0.2 scalar into xmm8 (broadcast later)
    movsd   .LC0(%rip), %xmm8
    vbroadcastsd %xmm8, %ymm12  # ymm12 = {0.2, 0.2, 0.2, 0.2}

    # Save original pointers for potential swap
    movq    %rdx, %r11          # r11 = A
    movq    %rcx, %r9           # r9  = B

    # Outer step loop
    movq    %rdi, %rax          # rax = tsteps counter
.Lstep_loop:
    testq   %rax, %rax
    jz      .Ldone

    # Pass 1: A -> B  (source=rdx=A, dest=rcx=B)
    movq    %r11, %rdx          # rdx = A
    movq    %r9, %rcx           # rcx = B
    call    .Lupdate_one_pass

    # Pass 2: B -> A  (source=rdx=B, dest=rcx=A)
    movq    %r9, %rdx           # rdx = B
    movq    %r11, %rcx          # rcx = A
    call    .Lupdate_one_pass

    decq    %rax
    jmp     .Lstep_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Helper: update all interior cells from source to destination
# Input: rdx = source matrix, rcx = dest matrix, rbx = n, r10 = row_bytes
.Lupdate_one_pass:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rbx, %r12          # r12 = n (loop bound)
    subq    $1, %r12            # r12 = n-1, last column index we need (we do interior only, so stop at n-2)

    # Row loop: i from 1 to n-2
    movq    $1, %rbp            # rbp = i (row loop counter)
.Lrow_loop:
    cmpq    %r12, %rbp          # i >= n-1 ? stop (but we want i <= n-2, so condition is i > n-2)
    jge     .Lrow_done

    # Compute base offsets for this row
    movq    %rbp, %r13          # r13 = i
    imulq   %rbx, %r13          # r13 = i*n (row offset)

    # Set up pointers: 
    # src_cur = rdx + r13*8   -> current row
    # dest_cur = rcx + r13*8
    leaq    (%rdx,%r13,8), %rsi    # rsi = &A[i,0]
    leaq    (%rcx,%r13,8), %rdi    # rdi = &B[i,0]

    # src_prev = rdx + (r13 - n)*8 = rdx + (r13 - n)*8
    movq    %r13, %r14
    subq    %rbx, %r14          # r14 = (i-1)*n
    leaq    (%rdx,%r14,8), %r8  # r8  = &A[i-1,0]

    # src_next = rdx + (r13 + n)*8
    leaq    (%rdx,%r13,8), %r9
    addq    %r10, %r9           # r9 = &A[i+1,0]

    # Column loop: j from 1 to n-2
    movq    $1, %rax            # rax = j

    # Check if we can vectorize: n >= 5 (i.e., at least 4 interior columns)
    cmpq    $4, %rbx
    jl      .Lscalar_loop

    # Vectorized loop: process 4 columns at a time
    movq    %rbx, %r11
    subq    $3, %r11            # r11 = n-3, max j start for 4 elements (j..j+3 <= n-2)
.Lvector_loop:
    cmpq    %r11, %rax
    jg      .Lscalar_loop

    # Load current row elements (j..j+3)
    vmovupd (%rsi,%rax,8), %ymm0      # ymm0 = A[i, j..j+3]
    # Left neighbor: load j-1..j+2 (shifted left)
    vmovupd -8(%rsi,%rax,8), %ymm1    # ymm1 = A[i, j-1..j+2]
    # Right neighbor: load j+1..j+4
    vmovupd 8(%rsi,%rax,8), %ymm2     # ymm2 = A[i, j+1..j+4]
    # Upper row
    vmovupd (%r8,%rax,8), %ymm3       # ymm3 = A[i-1, j..j+3]
    # Lower row
    vmovupd (%r9,%rax,8), %ymm4       # ymm4 = A[i+1, j..j+3]

    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm12, %ymm5, %ymm5

    vmovupd %ymm5, (%rdi,%rax,8)      # store to B[i, j..j+3]

    addq    $4, %rax
    jmp     .Lvector_loop

.Lscalar_loop:
    # Scalar remainder: handle columns j..n-2
    movq    %rbx, %r11
    subq    $1, %r11            # r11 = n-1, last column index (interior stops at n-2)
.Lscalar_inner:
    cmpq    %r11, %rax
    jge     .Lrow_inc

    # Load values: A[i,j], A[i,j-1], A[i,j+1], A[i-1,j], A[i+1,j]
    movsd   (%rsi,%rax,8), %xmm0      # xmm0 = A[i,j]
    movsd   -8(%rsi,%rax,8), %xmm1    # xmm1 = A[i,j-1]
    movsd   8(%rsi,%rax,8), %xmm2     # xmm2 = A[i,j+1]
    movsd   (%r8,%rax,8), %xmm3       # xmm3 = A[i-1,j]
    movsd   (%r9,%rax,8), %xmm4       # xmm4 = A[i+1,j]

    vaddsd  %xmm1, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmulsd  %xmm8, %xmm5, %xmm5     # multiply by 0.2

    movsd   %xmm5, (%rdi,%rax,8)    # store to B[i,j]

    incq    %rax
    jmp     .Lscalar_inner

.Lrow_inc:
    incq    %rbp
    jmp     .Lrow_loop

.Lrow_done:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

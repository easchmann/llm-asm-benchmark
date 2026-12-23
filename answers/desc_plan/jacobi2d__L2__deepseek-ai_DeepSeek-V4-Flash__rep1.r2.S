.globl jacobi2d
# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention

.text
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack

    movq %rdi, %r14        # tsteps
    movq %rsi, %r15        # n
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B

    # Precompute row stride in bytes: n * 8
    leaq (,%r15,8), %rbx   # rbx = row_stride

step_loop:
    testq %r14, %r14
    jz done

    # --- First half-step: A -> B (r12=A, r13=B) ---
    # We'll use r8=src_row0, r9=src_row1, r10=src_row2, r11=dst_row
    movq $1, %rbp          # i = 1
    movq %r15, %rax
    subq $1, %rax          # last interior row = n-1
    movq %rax, %r9         # use r9 as last row temporarily (but careful)
    # Actually, we'll just use rbp and compare directly to n-1.

row_loop_ab:
    # check i <= n-2
    leaq -1(%r15), %rax    # n-1
    cmpq %rax, %rbp
    jg row_done_ab

    # compute row pointers for i
    # src_row0 = A + (i-1)*row_stride
    leaq -1(%rbp), %rdi
    imulq %rbx, %rdi
    leaq (%r12,%rdi), %r8

    # src_row1 = A + i*row_stride
    movq %rbp, %rdi
    imulq %rbx, %rdi
    leaq (%r12,%rdi), %r9

    # src_row2 = A + (i+1)*row_stride
    leaq 1(%rbp), %rdi
    imulq %rbx, %rdi
    leaq (%r12,%rdi), %r10

    # dst_row = B + i*row_stride
    movq %rbp, %rdi
    imulq %rbx, %rdi
    leaq (%r13,%rdi), %r11

    # inner loop over columns j = 1 .. n-2
    movq $1, %rdi          # j = 1
    leaq -2(%r15), %rax    # n-2 (last interior column)
    cmpq %rax, %rdi
    jg col_done_ab

col_loop_ab:
    # scalar loop (simple, correct for all sizes)
    leaq 0(,%rdi,8), %rcx
    movsd (%r9,%rcx), %xmm0      # src[i][j]
    leaq -8(%r9,%rcx), %rsi
    addsd (%rsi), %xmm0          # + src[i][j-1]
    leaq 8(%r9,%rcx), %rsi
    addsd (%rsi), %xmm0          # + src[i][j+1]
    addsd (%r8,%rcx), %xmm0      # + src[i-1][j]
    addsd (%r10,%rcx), %xmm0     # + src[i+1][j]
    movsd .Lc20(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rcx)     # dst[i][j]

    incq %rdi
    leaq -1(%r15), %rax    # n-1
    cmpq %rax, %rdi
    jl col_loop_ab

col_done_ab:
    incq %rbp
    jmp row_loop_ab

row_done_ab:

    # --- Second half-step: B -> A (swap: r12=B, r13=A) ---
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13

    movq $1, %rbp          # i = 1
row_loop_ba:
    leaq -1(%r15), %rax    # n-1
    cmpq %rax, %rbp
    jg row_done_ba

    # compute row pointers for i
    leaq -1(%rbp), %rdi
    imulq %rbx, %rdi
    leaq (%r12,%rdi), %r8

    movq %rbp, %rdi
    imulq %rbx, %rdi
    leaq (%r12,%rdi), %r9

    leaq 1(%rbp), %rdi
    imulq %rbx, %rdi
    leaq (%r12,%rdi), %r10

    movq %rbp, %rdi
    imulq %rbx, %rdi
    leaq (%r13,%rdi), %r11

    movq $1, %rdi          # j = 1
    leaq -2(%r15), %rax    # n-2
    cmpq %rax, %rdi
    jg col_done_ba

col_loop_ba:
    leaq 0(,%rdi,8), %rcx
    movsd (%r9,%rcx), %xmm0
    leaq -8(%r9,%rcx), %rsi
    addsd (%rsi), %xmm0
    leaq 8(%r9,%rcx), %rsi
    addsd (%rsi), %xmm0
    addsd (%r8,%rcx), %xmm0
    addsd (%r10,%rcx), %xmm0
    movsd .Lc20(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r11,%rcx)

    incq %rdi
    leaq -1(%r15), %rax
    cmpq %rax, %rdi
    jl col_loop_ba

col_done_ba:
    incq %rbp
    jmp row_loop_ba

row_done_ba:

    # swap back for next iteration (now r12=A, r13=B again)
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13

    decq %r14
    jmp step_loop

done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.Lc20:
    .double 0.2

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save all arguments in callee-saved registers (no stack needed)
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %r12          # r12 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r14          # r14 = C
    movq    %r8,  %r15          # r15 = A
    movq    %r9,  %rbp          # rbp = B (safe to clobber frame pointer)

    # Convert alpha and beta to SSE for scalar arithmetic
    # xmm0 = alpha, xmm1 = beta (already loaded from caller)

    # Outer loop: i = 0 .. ni-1
    xorl    %r8d, %r8d          # r8 = i
.Li:
    cmpq    %rbx, %r8
    jge     .Ldone

    # Compute A_row_ptr = A + i*nk*8
    movq    %r8, %rax
    imulq   %r13, %rax          # i * nk
    leaq    (%r15,%rax,8), %r9  # r9 = A + i*nk*8

    # Compute C_row_ptr = C + i*nj*8
    movq    %r8, %rax
    imulq   %r12, %rax          # i * nj
    leaq    (%r14,%rax,8), %r10 # r10 = C + i*nj*8

    # Middle loop: j = 0 .. nj-1
    xorl    %ecx, %ecx          # rcx = j
.Lj:
    cmpq    %r12, %rcx
    jge     .Li_next

    # Compute B_col_ptr = B + j*8 (column j start, stride = nj*8)
    leaq    (%rbp,%rcx,8), %rdx # rdx = B + j*8

    # Accumulator: sum = 0.0 (in xmm2)
    vxorpd  %xmm2, %xmm2, %xmm2

    # Inner loop: k = 0 .. nk-1
    xorl    %edi, %edi          # rdi = k
.Lk:
    cmpq    %r13, %rdi
    jge     .Lk_done

    # Load a = A_row_ptr[k]
    vmovsd  (%r9,%rdi,8), %xmm3

    # Compute B index: k*nj + j  (address = B + (k*nj + j)*8)
    movq    %rdi, %rax
    imulq   %r12, %rax          # k * nj
    addq    %rcx, %rax          # k*nj + j
    vmovsd  (%rbp,%rax,8), %xmm4

    # sum += a * b
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incl    %edi
    jmp     .Lk

.Lk_done:
    # C[i][j] = alpha * sum + beta * C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2    # alpha * sum
    leaq    (%r10,%rcx,8), %rax    # C element pointer
    vmovsd  (%rax), %xmm3          # load old C
    vmulsd  %xmm1, %xmm3, %xmm3    # beta * old C
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    incl    %ecx
    jmp     .Lj

.Li_next:
    incl    %r8d
    jmp     .Li

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

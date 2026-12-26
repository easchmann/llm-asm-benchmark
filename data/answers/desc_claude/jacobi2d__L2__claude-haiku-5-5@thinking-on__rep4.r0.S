# jacobi2d: 2D 5-point Jacobi stencil, scalar SSE2, AT&T syntax, System V AMD64 ABI.
#
# void jacobi2d(long tsteps, long n, double *A, double *B);
#
# Each time step is two sweeps: B <- stencil(A), then A <- stencil(B).
# The source and destination pointers are swapped after each sweep, so the
# loop runs 2*tsteps sweeps and ends with A holding the result.

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdx, %r12                 # r12 = src base (A)
    mov  %rcx, %r13                 # r13 = dst base (B)
    mov  %rsi, %r8
    shl  $3, %r8                    # r8  = row stride in bytes (n*8)
    lea  -1(%rsi), %r9              # r9  = n-1 (exclusive upper bound for i, j)
    movsd .LC0(%rip), %xmm15        # xmm15 = 0.2
    lea  (%rdi,%rdi), %rdi          # rdi = number of sweeps = 2*tsteps (tsteps >= 1)

phase_loop:
    test %rdi, %rdi
    jz   done

    lea  (%r12,%r8), %r10           # r10 = &src[1][0]
    lea  (%r13,%r8), %r11           # r11 = &dst[1][0]
    mov  $1, %r14                   # i = 1

row_loop:
    cmp  %r9, %r14
    jge  row_done

    mov  %r10, %rax
    sub  %r8, %rax                  # rax = &src[i-1][0]
    lea  (%r10,%r8), %rbx           # rbx = &src[i+1][0]
    mov  $1, %r15                   # j = 1

col_loop:
    cmp  %r9, %r15
    jge  col_done

    movsd   (%r10,%r15,8), %xmm0    # src[i][j]
    addsd  -8(%r10,%r15,8), %xmm0   # + src[i][j-1]
    addsd   8(%r10,%r15,8), %xmm0   # + src[i][j+1]
    addsd   (%rbx,%r15,8), %xmm0    # + src[i+1][j]
    addsd   (%rax,%r15,8), %xmm0    # + src[i-1][j]
    mulsd  %xmm15, %xmm0            # * 0.2
    movsd  %xmm0, (%r11,%r15,8)     # dst[i][j]

    inc  %r15
    jmp  col_loop

col_done:
    add  %r8, %r10
    add  %r8, %r11
    inc  %r14
    jmp  row_loop

row_done:
    xchg %r12, %r13                 # swap roles of A and B
    dec  %rdi
    jmp  phase_loop

done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits

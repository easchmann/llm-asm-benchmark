.text
.globl bicg
.type bicg, @function

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi: m
    # rsi: n
    # rdx: A (const double *)
    # rcx: s (double *)
    # r8:  q (double *)
    # r9:  p (const double *)
    # [rsp+8]: r (const double *)

    # Save callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbp, rsp

    # Load r pointer from stack
    # After pushing 6 registers (48 bytes) and saving rbp (8 bytes), 
    # original rsp is at rbp+8
    mov r12, [rbp+8]      # r vector pointer

    # Compute q = A * p (each q[i] = dot(A_row_i, p))
    # Outer loop: i from 0 to n-1
    movq $0, %r13         # i
.Lq_outer:
    cmpq %rsi, %r13       # compare i with n
    jge .Lq_outer_done

    # Initialize accumulator for q[i] (scalar double in xmm0)
    xorpd %xmm0, %xmm0

    # Inner loop: j from 0 to m-1
    movq $0, %r14         # j
.Lq_inner:
    cmpq %rdi, %r14
    jge .Lq_inner_done

    # offset = i*m + j
    movq %r13, %rax
    imulq %rdi, %rax
    addq %r14, %rax

    # Load A[i*m+j]
    movsd (%rdx, %rax, 8), %xmm1

    # Load p[j]
    movsd (%r9, %r14, 8), %xmm2

    # Multiply and add to accumulator
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r14
    jmp .Lq_inner
.Lq_inner_done:

    # Store q[i]
    movsd %xmm0, (%r8, %r13, 8)

    incq %r13
    jmp .Lq_outer
.Lq_outer_done:

    # Compute s = A^T * r (each s[j] = sum_i A[i*m+j] * r[i])
    # Outer loop: j from 0 to m-1
    movq $0, %r13         # j
.Ls_outer:
    cmpq %rdi, %r13       # compare j with m
    jge .Ls_outer_done

    # Initialize accumulator for s[j] (scalar double in xmm0)
    xorpd %xmm0, %xmm0

    # Inner loop: i from 0 to n-1
    movq $0, %r14         # i
.Ls_inner:
    cmpq %rsi, %r14
    jge .Ls_inner_done

    # offset = i*m + j
    movq %r14, %rax
    imulq %rdi, %rax
    addq %r13, %rax

    # Load A[i*m+j]
    movsd (%rdx, %rax, 8), %xmm1

    # Load r[i]
    movsd (%r12, %r14, 8), %xmm2

    # Multiply and add to accumulator
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r14
    jmp .Ls_inner
.Ls_inner_done:

    # Store s[j]
    movsd %xmm0, (%rcx, %r13, 8)

    incq %r13
    jmp .Ls_outer
.Ls_outer_done:

    # Epilogue
    leave
    ret

.size bicg, .-bicg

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
    # After pushing 6 registers, the argument is at rbp + 8
    mov r12, [rbp+8]      # r vector

    # Compute q = A * p (each q[i] = dot(A_row_i, p))
    # Outer loop: i from 0 to n-1
    mov r13, $0            # i
.Lq_outer:
    cmp r13, rsi          # compare i with n
    jge .Lq_outer_done

    # Initialize accumulator for q[i] (scalar double in xmm0)
    xorpd xmm0, xmm0

    # Inner loop: j from 0 to m-1
    mov r14, $0            # j
.Lq_inner:
    cmp r14, rdi
    jge .Lq_inner_done

    # offset = i*m + j
    mov rax, r13
    imul rax, rdi
    add rax, r14

    # Load A[i*m+j]
    movsd xmm1, [rdx + rax*8]

    # Load p[j]
    movsd xmm2, [r9 + r14*8]

    # Multiply and add to accumulator
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc r14
    jmp .Lq_inner
.Lq_inner_done:

    # Store q[i]
    movsd [r8 + r13*8], xmm0

    inc r13
    jmp .Lq_outer
.Lq_outer_done:

    # Compute s = A^T * r (each s[j] = sum_i A[i*m+j] * r[i])
    # Outer loop: j from 0 to m-1
    mov r13, $0            # j
.Ls_outer:
    cmp r13, rdi          # compare j with m
    jge .Ls_outer_done

    # Initialize accumulator for s[j] (scalar double in xmm0)
    xorpd xmm0, xmm0

    # Inner loop: i from 0 to n-1
    mov r14, $0            # i
.Ls_inner:
    cmp r14, rsi
    jge .Ls_inner_done

    # offset = i*m + j
    mov rax, r14
    imul rax, rdi
    add rax, r13

    # Load A[i*m+j]
    movsd xmm1, [rdx + rax*8]

    # Load r[i]
    movsd xmm2, [r12 + r14*8]

    # Multiply and add to accumulator
    mulsd xmm1, xmm2
    addsd xmm0, xmm1

    inc r14
    jmp .Ls_inner
.Ls_inner_done:

    # Store s[j]
    movsd [rcx + r13*8], xmm0

    inc r13
    jmp .Ls_outer
.Ls_outer_done:

    # Epilogue
    leave
    ret

.size bicg, .-bicg

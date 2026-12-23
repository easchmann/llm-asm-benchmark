.text
.globl bicg
.type bicg, @function

bicg:
    # Prologue - save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp

    # Arguments:
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # 7th arg (r) is at original rsp + 8
    # After 8 pushes, original rsp = rbp + 64
    # So r is at rbp + 64 + 8 = rbp + 72
    movq    %rdi, %r14          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r15          # A base
    movq    %rcx, %rbx          # s base
    movq    %r8,  %r11          # q base
    movq    %r9,  %r10          # p base
    movq    72(%rbp), %r12      # r base (arg7)

    # Zero out s[0..m-1]
    # Use scalar loop for simplicity and correctness
    xorq    %rcx, %rcx          # j = 0
    vzeroall                    # zero all vector registers (or just use scalar)
    # Actually, let's just zero scalar
    zero_s_loop:
    cmpq    %r14, %rcx
    jge     zero_s_done
    movsd   .Lzero(%rip), (%rbx, %rcx, 8)
    incq    %rcx
    jmp     zero_s_loop
zero_s_done:

    # Main outer loop
    xorq    %rax, %rax          # i = 0

outer_loop:
    cmpq    %r13, %rax
    jge     outer_loop_done

    # Initialize q accumulator to zero
    xorpd   %xmm6, %xmm6

    # A_row = A + i*m
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%r15, %rcx, 8), %rdx   # rdx = A_row pointer (byte offset i*m*8)

    # Load r[i]
    movsd   (%r12, %rax, 8), %xmm0

    # Inner loop over j
    xorq    %rcx, %rcx          # j = 0

inner_loop:
    cmpq    %r14, %rcx
    jge     inner_loop_done

    # A[i*m + j]
    movsd   (%rdx, %rcx, 8), %xmm1    # A_val

    # p[j]
    movsd   (%r10, %rcx, 8), %xmm2    # p_val

    # q_acc += A_val * p_val
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm6       # xmm6 accumulates q[i]

    # s[j] += r[i] * A_val
    movsd   (%rdx, %rcx, 8), %xmm1    # reload A_val since it was overwritten
    mulsd   %xmm0, %xmm1              # xmm1 = r[i] * A_val
    movsd   (%rbx, %rcx, 8), %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm5, (%rbx, %rcx, 8)

    incq    %rcx
    jmp     inner_loop

inner_loop_done:
    # Store q[i] = q_acc (xmm6)
    movsd   %xmm6, (%r11, %rax, 8)

    incq    %rax
    jmp     outer_loop

outer_loop_done:
    # Epilogue
    movq    %rbp, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg

.section .rodata
.Lzero:
    .double 0.0

/* call-id: 502483 */

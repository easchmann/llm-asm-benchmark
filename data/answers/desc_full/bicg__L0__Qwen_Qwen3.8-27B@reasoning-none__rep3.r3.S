.text
.globl bicg
.type bicg, @function

bicg:
    # Args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
    # System V calling convention
    # m, n are at least 1

    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    # Save r (6th arg) which is at [rsp+8] before pushes, now at [rsp+48]
    # After 6 pushes: rsp has moved down by 48 bytes
    # r was at original rsp+8, now it's at current rsp + 8 + 48 = rsp+56
    movq    56(%rsp), %r11        # r11 = r pointer

    # Save other args in callee-saved registers
    movq    %rdi, %rbx            # rbx = m
    movq    %rsi, %r12            # r12 = n
    movq    %rdx, %r13            # r13 = A
    movq    %rcx, %r14            # r14 = s
    movq    %r8,  %r15            # r15 = q
    movq    %r9,  %rdx            # rdx = p

    # Initialize s[0..m-1] = 0.0
    # Use a loop
    xorq    %rcx, %rcx            # i = 0
    xorps   %xmm0, %xmm0          # xmm0 = 0.0

.Linit_s:
    cmpq    %rbx, %rcx
    jae     .Linit_s_done
    movsd   %xmm0, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Linit_s
.Linit_s_done:

    # Outer loop: for i = 0 to n-1
    xorq    %rax, %rax            # i = 0

.Louter:
    cmpq    %r12, %rax
    jae     .Louter_done

    # q[i] = 0.0
    xorps   %xmm3, %xmm3          # xmm3 = 0.0 (q[i] accumulator)

    # Load r[i]
    movsd   (%r11,%rax,8), %xmm0  # xmm0 = r[i]

    # Compute A row pointer: &A[i*m]
    movq    %rbx, %rcx
    imulq   %rax, %rcx            # rcx = i * m
    addq    %r13, %rcx            # rcx = &A[i*m]

    # Inner loop: for j = 0 to m-1
    xorq    %rsi, %rsi            # j = 0

.Linner:
    cmpq    %rbx, %rsi
    jae     .Linner_done

    # Load A[i*m + j]
    movsd   (%rcx,%rsi,8), %xmm1  # xmm1 = A[i*m+j]

    # s[j] += r[i] * A[i*m+j]
    movsd   %xmm0, %xmm4          # xmm4 = r[i]
    mulsd   %xmm1, %xmm4          # xmm4 = r[i] * A[i*m+j]
    movsd   (%r14,%rsi,8), %xmm6  # xmm6 = s[j]
    addsd   %xmm4, %xmm6          # xmm6 = s[j] + r[i]*A[i*m+j]
    movsd   %xmm6, (%r14,%rsi,8)  # s[j] = xmm6

    # q[i] += A[i*m+j] * p[j]
    movsd   (%rdx,%rsi,8), %xmm5  # xmm5 = p[j]
    mulsd   %xmm1, %xmm5          # xmm5 = A[i*m+j] * p[j]
    addsd   %xmm5, %xmm3          # xmm3 = q[i] + A[i*m+j]*p[j]

    incq    %rsi
    jmp     .Linner
.Linner_done:

    # Store q[i]
    movsd   %xmm3, (%r15,%rax,8)

    incq    %rax
    jmp     .Louter
.Louter_done:

    # Restore callee-saved registers
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp

    ret

.size bicg, .-bicg

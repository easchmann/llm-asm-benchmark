.text
.globl bicg
.type bicg, @function

bicg:
    # Args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+8]=r
    # Save callee-saved: rbx, rbp, r12-r15
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    # 6 pushes = 48 bytes. r (6th arg) is now at [%rsp+56]

    movq    56(%rsp), %r11        # r11 = r
    movq    %rdi, %rbx            # rbx = m
    movq    %rsi, %r12            # r12 = n
    movq    %rdx, %r13            # r13 = A
    movq    %rcx, %r14            # r14 = s
    movq    %r8,  %r15            # r15 = q
    movq    %r9,  %rdx            # rdx = p

    # Init s[0..m-1] = 0.0
    xorq    %rcx, %rcx
    xorps   %xmm0, %xmm0         # xmm0 = 0.0
.Linit_s:
    cmpq    %rbx, %rcx
    jae     .Linit_s_done
    movsd   %xmm0, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Linit_s
.Linit_s_done:

    # Outer: i=0..n-1
    xorq    %rax, %rax
.Louter:
    cmpq    %r12, %rax
    jae     .Louter_done

    # q[i]=0
    xorps   %xmm3, %xmm3         # xmm3 = 0.0
    movsd   %xmm3, (%r15,%rax,8)

    # xmm0 = r[i]
    movsd   (%r11,%rax,8), %xmm0
    # save r[i] on stack for reuse
    movsd   %xmm0, 8(%rsp)

    # Arow = A + i*m
    movq    %rbx, %rcx
    imulq   %rax, %rcx
    addq    %r13, %rcx            # rcx = &A[i*m]

    # q[i] accumulator in xmm3 (already 0)
    # s[j] updates in place

    xorq    %rsi, %rsi            # j=0
.Linner:
    cmpq    %rbx, %rsi
    jae     .Linner_done

    # xmm1 = A[i*m+j]
    movsd   (%rcx,%rsi,8), %xmm1

    # s[j] += r[i]*A[i*m+j]
    # xmm4 = r[i] * A[i*m+j]
    movsd   8(%rsp), %xmm4        # xmm4 = r[i]
    mulsd   %xmm1, %xmm4          # xmm4 = r[i]*A[i*m+j]
    # s[j] += xmm4
    movsd   (%r14,%rsi,8), %xmm6  # xmm6 = s[j]
    addsd   %xmm4, %xmm6          # xmm6 += r[i]*A[i*m+j]
    movsd   %xmm6, (%r14,%rsi,8)  # s[j] = xmm6

    # q[i] += A[i*m+j]*p[j]
    # xmm5 = A[i*m+j]*p[j]
    movsd   (%rdx,%rsi,8), %xmm5  # xmm5 = p[j]
    mulsd   %xmm1, %xmm5          # xmm5 = A[i*m+j]*p[j]
    # q[i] += xmm5
    addsd   %xmm5, %xmm3          # xmm3 += A[i*m+j]*p[j]

    incq    %rsi
    jmp     .Linner
.Linner_done:

    # Store q[i]
    movsd   %xmm3, (%r15,%rax,8)

    incq    %rax
    jmp     .Louter
.Louter_done:

    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size bicg, .-bicg

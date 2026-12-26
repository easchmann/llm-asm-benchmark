    .text
    .globl syrk
    .type syrk, @function

    # System V ABI (x86-64):
    #   %rdi = n (long)
    #   %rsi = m (long)
    #   %xmm0 = alpha (double)
    #   %xmm1 = beta (double)
    #   %rdx = C (double*)
    #   %rcx = A (const double*)

syrk:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r11
    push %r10

    mov %rdi, %rbx        # rbx = n
    mov %rsi, %r12        # r12 = m
    mov %rdx, %r13        # r13 = C
    mov %rcx, %r14        # r14 = A
    movsd %xmm0, %xmm3    # xmm3 = alpha
    movsd %xmm1, %xmm4    # xmm4 = beta

    # If n is 0, return immediately
    cmp $0, %rbx
    je .Ldone

    # i = 0
    xor %r15, %r15

.Louter:
    # j = 0
    xor %r11, %r11

.Lmid:
    cmp %r15, %r11
    jg .Lmid_done

    # Compute pointers to A[i] and A[j]
    mov %r15, %rax
    imul %r12, %rax
    lea (%r14,%rax,8), %rax      # rax = &A[i][0]

    mov %r11, %rdx
    imul %r12, %rdx
    lea (%r14,%rdx,8), %rdx      # rdx = &A[j][0]

    # Compute dot product of A[i] and A[j] over m elements
    # We'll process 4 doubles at a time with AVX if possible, otherwise SSE2

    # Use SSE2 approach: process 2 doubles at a time
    xorpd %xmm0, %xmm0           # acc_lo
    xorpd %xmm5, %xmm5           # acc_hi
    xor %r10, %r10              # k = 0

    # Process pairs
    cmp $2, %r12
    jl .Linner_single_start      # if m < 2, handle single

.Linner:
    movapd (%rax,%r10,8), %xmm1  # A[i][k], A[i][k+1]
    movapd (%rdx,%r10,8), %xmm2  # A[j][k], A[j][k+1]
    mulpd %xmm2, %xmm1           # xmm1 = A[i][k]*A[j][k], A[i][k+1]*A[j][k+1]
    addpd %xmm1, %xmm0           # accumulate

    add $2, %r10
    cmp $2, %r12
    jge .Linner
    cmp %r10, %r12
    jl .Linner

    # Sum the two lanes of xmm0
    movapd %xmm0, %xmm1
    shufpd $1, %xmm0, %xmm1
    addpd %xmm0, %xmm1         # xmm1 = scalar dot product from pairs

    # Check if there's an odd element left
    test $1, %r12
    jz .Linner_even

    # Handle the last single element at index m-1
    mov %r12, %r10
    dec %r10                    # r10 = m-1
    movsd (%rax,%r10,8), %xmm2
    movsd (%rdx,%r10,8), %xmm5
    mulsd %xmm5, %xmm2
    addsd %xmm2, %xmm1         # add to dot product

.Linner_even:
    # xmm1 contains the dot product in both lanes (after addpd)
    # Actually, after shufpd and addpd, both lanes have the sum
    # We just need to extract the low 64 bits
    movapd %xmm1, %xmm0         # xmm0 = dot product in both lanes
    movsd %xmm0, %xmm2          # extract to xmm2 as scalar

    # C[i*n + j] = beta * C[i*n + j] + alpha * dot
    mov %r15, %rax
    imul %rbx, %rax
    add %r11, %rax
    lea (%r13,%rax,8), %rax    # rax = &C[i*n + j]

    movsd (%rax), %xmm2
    mulsd %xmm4, %xmm2         # xmm2 = beta * C[i*n+j]
    mulsd %xmm3, %xmm0         # xmm0 = alpha * dot
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rax)

    inc %r11
    jmp .Lmid

.Linner_single_start:
    # m is 1 (since m >= 1)
    movsd (%rax), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    # xmm1 contains the product in low 64 bits, high 64 bits are garbage
    # Put it in xmm0
    movsd %xmm1, %xmm0         # xmm0 = dot product in low 64 bits

    jmp .Linner_even

.Lmid_done:
    inc %r15
    cmp %rbx, %r15
    jl .Louter

.Ldone:
    pop %r10
    pop %r11
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size syrk, .-syrk

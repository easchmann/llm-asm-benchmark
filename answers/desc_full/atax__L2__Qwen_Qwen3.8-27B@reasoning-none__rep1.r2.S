.file "atax.S"
.text
.globl atax
.type atax, @function

atax:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # System V calling convention:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    mov     %rdi, %r12    # r12 = m
    mov     %rsi, %r13    # r13 = n
    mov     %rdx, %r14    # r14 = A
    mov     %rcx, %r15    # r15 = x
    mov     %r8,  %rbx    # rbx = y
    mov     %r9,  %rbp    # rbp = tmp

    # === Step 1: tmp = A * x ===
    # tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    #
    # Free general-purpose registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # We'll use:
    #   rax - general temp
    #   rcx - outer loop counter (i for step 1, j for step 2)
    #   rdx - inner loop counter
    #   rsi - scratch pointer or temp
    #   r8  - scratch
    #   r9  - base pointer for current row/column
    #   r10 - temp
    #   r11 - temp

    test    %r12, %r12
    jle     L_to_step2

    xor     %rcx, %rcx    # i = 0

L_step1_i:
    # base_A_row = A + i * n * 8
    mov     %rcx, %rax
    imul    %r13, %rax
    shl     $3, %rax
    add     %r14, %rax    # rax = &A[i*n + 0]

    # dot product: sum = 0
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1  # second accumulator for unrolling
    mov     %r13, %rdx    # rdx = n (loop counter)
    mov     %rax, %r9     # r9 = pointer to current A row
    mov     %r15, %r8     # r8 = pointer to x

    test    %rdx, %rdx
    jle     L_step1_i_done

    # Unroll by 2
    cmp     $2, %rdx
    jb      L_step1_tail

L_step1_body:
    # Load A[j] and x[j]
    movsd   0(%r9), %xmm2
    movsd   0(%r8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    # j+1
    movsd   8(%r9), %xmm2
    movsd   8(%r8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    add     $16, %r9
    add     $16, %r8
    sub     $2, %rdx
    cmp     $2, %rdx
    jge     L_step1_body

    # Combine accumulators
    addsd   %xmm1, %xmm0

L_step1_tail:
    # Handle remaining 1 element if odd
    test    %rdx, %rdx
    je      L_step1_i_done

    movsd   0(%r9), %xmm2
    movsd   0(%r8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

L_step1_i_done:
    # Store tmp[i] = xmm0
    mov     %rcx, %rax
    shl     $3, %rax
    add     %rbp, %rax
    movsd   %xmm0, 0(%rax)

    inc     %rcx
    cmp     %r12, %rcx
    jb      L_step1_i

L_to_step2:
    # === Step 2: y = A^T * tmp ===
    # y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]

    test    %r13, %r13
    jle     L_done

    xor     %rcx, %rcx    # j = 0

L_step2_j:
    # For fixed j, iterate i from 0 to m-1
    # A[i*n + j] = A + (i*n + j)*8
    # tmp[i] = tmp + i*8

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    mov     %r12, %rdx    # rdx = m (loop counter for i)
    mov     %rcx, %r8     # r8 = j
    mov     %r14, %r9     # r9 = A base

    # We need to access A[i*n + j] which is strided by n*8 bytes
    # This is less cache-friendly but let's do it straightforwardly

    test    %rdx, %rdx
    jle     L_step2_j_done

    # We'll iterate i from 0 to m-1
    # Use pointer to first element: A + j*8, then step by n*8

    mov     %r8, %rax     # rax = j
    shl     $3, %rax
    add     %r14, %rax    # rax = &A[0*n + j] = &A[j]
    mov     %rax, %r9     # r9 = current A element pointer

    mov     %rbp, %r8     # r8 = &tmp[0]

    # Step size in bytes: n * 8
    mov     %r13, %rax
    shl     $3, %rax
    mov     %rax, %r10    # r10 = stride = n * 8

    # We'll do a simple loop since stride access prevents easy unrolling
    # For simplicity, let's just iterate one at a time
    # Actually, let's do unroll by 2 if m is even

    cmp     $2, %rdx
    jb      L_step2_tail

L_step2_body:
    # i-th element: A[i*n + j]
    movsd   0(%r9), %xmm2
    movsd   0(%r8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    # (i+1)-th element
    add     %r10, %r9
    add     $8, %r8
    movsd   0(%r9), %xmm2
    movsd   0(%r8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    add     %r10, %r9
    add     $8, %r8
    sub     $2, %rdx
    cmp     $2, %rdx
    jge     L_step2_body

    addsd   %xmm1, %xmm0

L_step2_tail:
    test    %rdx, %rdx
    je      L_step2_j_done

    movsd   0(%r9), %xmm2
    movsd   0(%r8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

L_step2_j_done:
    # Store y[j] = xmm0
    mov     %rcx, %rax
    shl     $3, %rax
    add     %rbx, %rax
    movsd   %xmm0, 0(%rax)

    inc     %rcx
    cmp     %r13, %rcx
    jb      L_step2_j

L_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits

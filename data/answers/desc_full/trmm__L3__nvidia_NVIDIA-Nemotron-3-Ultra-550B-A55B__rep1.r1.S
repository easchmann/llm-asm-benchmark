.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Argument registers (System V AMD64):
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    mov     %rdi, %rbx        # rbx = m
    mov     %rsi, %r12        # r12 = n
    mov     %rcx, %r13        # r13 = A
    mov     %r8,  %r14        # r14 = B
    vbroadcastsd %xmm0, %ymm0 # ymm0 = alpha (broadcast to 4 doubles)

    # Outer loop over i = 0 .. m-1
    xor     %r15, %r15        # r15 = i = 0

.loop_i:
    cmp     %r15, %rbx
    jge     .end_i            # if i >= m, exit outer loop

    # Compute byte pointer to row i of B: B + i*n*8
    mov     %r15, %rbp
    imul    %r12, %rbp        # rbp = i * n (elements)
    lea     (%r14,%rbp,8), %rbp   # rbp = B + i*n*8 (byte pointer)

    # Compute byte pointer to column i of A: A + i*8
    lea     (%r13,%r15,8), %r11   # r11 = A + i*8

    # Vector loop over columns (chunks of 4)
    xor     %r10, %r10        # r10 = j = 0
    mov     %r12, %rax
    and     $-4, %rax         # rax = n_vec = n & ~3 (number of vector columns)
    test    %rax, %rax
    jz      .scalar_cols      # if n < 4, skip vector loop

.vector_cols:
    # Load B[i, j:j+3] into ymm1 (accumulator)
    vmovupd (%rbp,%r10,8), %ymm1

    # Inner loop over k = i+1 .. m-1
    lea     1(%r15), %r9      # r9 = k = i+1
    cmp     %r9, %rbx
    jle     .after_k_vec      # if i+1 >= m, skip k loop

    # Initialize km = k*m, kn = k*n
    mov     %r9, %r8
    imul    %rbx, %r8         # r8 = km = k*m
    mov     %r9, %rdx
    imul    %r12, %rdx        # rdx = kn = k*n

.k_loop_vec:
    # Load A[k,i] = *(A + (k*m + i)*8) = *(r11 + km*8)
    vbroadcastsd (%r11,%r8,8), %ymm2   # broadcast A[k,i] to ymm2

    # Load B[k, j:j+3] = *(B + kn*8 + j*8)
    vmovupd (%r14,%rdx,8), %ymm3       # load 4 doubles from B row k

    # Accumulate: ymm1 += ymm2 * ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1

    # Increment k
    inc     %r9             # k++
    add     %rbx, %r8       # km += m
    add     %r12, %rdx      # kn += n
    cmp     %r9, %rbx
    jg      .k_loop_vec     # while k < m

.after_k_vec:
    # Multiply accumulator by alpha
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store result to B[i, j:j+3]
    vmovupd %ymm1, (%rbp,%r10,8)

    # Next column chunk
    add     $4, %r10
    cmp     %r10, %rax
    jg      .vector_cols

.scalar_cols:
    # Handle remaining columns (n % 4) with scalar code
    mov     %r12, %rax
    sub     %r10, %rax      # rax = n - j (remaining columns)
    test    %rax, %rax
    jz      .next_i

.scalar_col_loop:
    # Load B[i, j] (scalar)
    movsd   (%rbp,%r10,8), %xmm1

    # Inner loop over k = i+1 .. m-1
    lea     1(%r15), %r9    # r9 = k = i+1
    cmp     %r9, %rbx
    jle     .after_k_scalar # if i+1 >= m, skip k loop

    mov     %r9, %r8
    imul    %rbx, %r8       # r8 = km = k*m
    mov     %r9, %rdx
    imul    %r12, %rdx      # rdx = kn = k*n

.k_loop_scalar:
    # Load A[k,i]
    movsd   (%r11,%r8,8), %xmm2    # A[k,i]
    # Load B[k,j]
    movsd   (%r14,%rdx,8), %xmm3   # B[k,j]
    mulsd   %xmm3, %xmm2           # xmm2 = A[k,i] * B[k,j]
    addsd   %xmm2, %xmm1           # accumulate

    inc     %r9
    add     %rbx, %r8
    add     %r12, %rdx
    cmp     %r9, %rbx
    jg      .k_loop_scalar

.after_k_scalar:
    # Multiply by alpha
    mulsd   %xmm0, %xmm1
    # Store result
    movsd   %xmm1, (%rbp,%r10,8)

    inc     %r10
    dec     %rax
    jnz     .scalar_col_loop

.next_i:
    inc     %r15
    jmp     .loop_i

.end_i:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size trmm, .-trmm

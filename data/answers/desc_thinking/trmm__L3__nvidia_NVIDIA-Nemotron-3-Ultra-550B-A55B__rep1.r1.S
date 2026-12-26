.section .text
.global trmm
.type trmm, @function

trmm:
    push    %rbx                    # save callee-saved registers
    push    %r12

    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    mov     %rdi, %r8               # r8 = m
    mov     %rsi, %r9               # r9 = n
    mov     %rdx, %r10              # r10 = A
    mov     %rcx, %r11              # r11 = B
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha (broadcast to 4 doubles)

    # Compute vector loop limit: n_vec = n - 4 (signed)
    mov     %r9, %r12
    sub     $4, %r12                # r12 = n - 4

    xor     %rax, %rax              # i = 0

.outer_loop:
    cmp     %r8, %rax
    jge     .outer_done

    # B_i_base = B + i * n * 8
    imul    %r9, %rax, %rbx         # %rbx = i * n (elements)
    lea     (%r11,%rbx,8), %rbx     # %rbx = B + i*n*8 (byte address)

    # Vector loop over j (step 4)
    xor     %rcx, %rcx              # j = 0

.vec_loop:
    cmp     %r12, %rcx
    jg      .vec_done               # if j > n-4 (signed), done

    # Load B[i][j:j+3] into ymm1
    vmovupd (%rbx,%rcx,8), %ymm1

    # Inner loop over k = i+1 .. m-1
    lea     1(%rax), %rdx           # k = i+1
    cmp     %r8, %rdx
    jge     .k_done_vec

    # ptr_A = A + (k*m + i)*8
    mov     %rdx, %rsi
    imul    %r8, %rsi               # rsi = k*m
    add     %rax, %rsi              # + i
    lea     (%r10,%rsi,8), %rsi     # byte address

    # ptr_B = B + (k*n + j)*8
    mov     %rdx, %rdi
    imul    %r9, %rdi               # rdi = k*n
    add     %rcx, %rdi              # + j
    lea     (%r11,%rdi,8), %rdi     # byte address

.k_loop_vec:
    # Broadcast A[k][i]
    vbroadcastsd (%rsi), %ymm2
    # Load B[k][j:j+3]
    vmovupd (%rdi), %ymm3
    # Multiply: ymm2 = A_ki * B_kj
    vmulpd  %ymm2, %ymm3, %ymm2
    # Accumulate: ymm1 += ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    # Increment k, ptr_A, ptr_B
    inc     %rdx
    lea     (%rsi,%r8,8), %rsi      # ptr_A += m*8
    lea     (%rdi,%r9,8), %rdi      # ptr_B += n*8
    cmp     %r8, %rdx
    jl      .k_loop_vec

.k_done_vec:
    # Multiply by alpha
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store to B[i][j:j+3]
    vmovupd %ymm1, (%rbx,%rcx,8)

    add     $4, %rcx
    jmp     .vec_loop

.vec_done:
    # Clear upper halves of YMM registers before using SSE instructions
    vzeroupper

    # Scalar remainder loop for j from (n & ~3) to n-1
.scalar_loop:
    cmp     %r9, %rcx
    jge     .scalar_done

    # Load B[i][j]
    movsd   (%rbx,%rcx,8), %xmm1

    # Inner loop over k
    lea     1(%rax), %rdx
    cmp     %r8, %rdx
    jge     .k_done_scalar

    mov     %rdx, %rsi
    imul    %r8, %rsi
    add     %rax, %rsi
    lea     (%r10,%rsi,8), %rsi

    mov     %rdx, %rdi
    imul    %r9, %rdi
    add     %rcx, %rdi
    lea     (%r11,%rdi,8), %rdi

.k_loop_scalar:
    movsd   (%rsi), %xmm2
    movsd   (%rdi), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    inc     %rdx
    lea     (%rsi,%r8,8), %rsi
    lea     (%rdi,%r9,8), %rdi
    cmp     %r8, %rdx
    jl      .k_loop_scalar

.k_done_scalar:
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rcx,8)

    inc     %rcx
    jmp     .scalar_loop

.scalar_done:
    inc     %rax
    jmp     .outer_loop

.outer_done:
    pop     %r12
    pop     %rbx
    ret

.size trmm, .-trmm

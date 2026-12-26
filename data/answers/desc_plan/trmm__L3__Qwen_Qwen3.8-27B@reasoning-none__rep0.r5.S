.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r13        # m
    movq    %rsi, %r14        # n
    movq    %rdx, %r8         # A
    movq    %rcx, %r9         # B

    # Broadcast alpha
    vmovsd  %xmm0, %ymm15     # ymm15 = broadcast(alpha)

    # Compute m*8 and n*8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %rbp        # m*8

    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, %rbx        # n*8

    # i = 0
    xorq    %r11, %r11

.outer_loop:
    cmpq    %r13, %r11
    jge     .done

    # B_row_i = B + i * n*8
    movq    %r11, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    movq    %rax, %r10        # r10 = B_row_i

    # k = i + 1
    leaq    1(%r11), %r12     # r12 = k

.k_loop:
    cmpq    %r13, %r12
    jge     .scale_row

    # Load a = A[k][i] = A + k*m + i
    # offset = (k*m + i) * 8
    movq    %r12, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    shlq    $3, %rax
    addq    %r8, %rax

    vmovsd  (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # B_row_k = B + k * n*8
    movq    %r12, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    movq    %rax, %r15        # r15 = B_row_k

    # Vector loop over j: process 8 doubles at a time
    movq    %r14, %rax        # n
    shrq    $3, %rax          # rax = n/8 (number of vector chunks)

    xorq    %r11, %r11        # j_chunk = 0 (using r11 as temp, will restore i later)
    # Wait, r11 is i. We need to preserve i. Let's use a different approach.
    # We'll save i and restore it, or use a different register.
    # Since we only have r11 for i, and we need a j_chunk counter, let's
    # be careful. Actually, we can recompute i from the outer loop if needed,
    # but it's easier to just use rsi or another scratch reg.
    # Let's use rsi for j_chunk since it's caller-saved.

    movq    %r14, %rax
    shrq    $3, %rax
    movq    %rax, %rsi        # rsi = n/8

    xorq    %rax, %rax        # j_chunk = 0

.vec_loop:
    cmpq    %rsi, %rax
    jge     .tail_start

    movq    %rax, %rcx
    shlq    $6, %rcx          # offset = j_chunk * 64

    vmovupd (%r10, %rcx), %ymm0
    vmovupd (%r15, %rcx), %ymm2

    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%r10, %rcx)

    incq    %rax
    jmp     .vec_loop

.tail_start:
    # Tail: handle n % 8 remaining elements
    movq    %r14, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .next_k

    # Start offset for tail
    movq    %r14, %rcx
    shrq    $3, %rcx
    shlq    $6, %rcx          # offset = (n/8) * 64

    # Pointers for tail
    movq    %r10, %rdx
    addq    %rcx, %rdx        # rdx = &B[i, tail_start]
    movq    %r15, %rcx
    addq    %rcx, %rcx        # rcx = &B[k, tail_start]

    movq    %r14, %rax
    andq    $7, %rax          # rax = n_rem (count)

.tail_loop:
    movsd   (%rdx), %xmm3
    movsd   (%rcx), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    movsd   %xmm3, (%rdx)

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rax
    jg      .tail_loop

.next_k:
    incq    %r12
    jmp     .k_loop

.scale_row:
    # Scale B_row_i by alpha
    movq    %r14, %rax
    shrq    $3, %rax
    movq    %rax, %rsi        # n/8

    xorq    %rax, %rax        # j_chunk = 0

.scale_vec:
    cmpq    %rsi, %rax
    jge     .scale_tail_start

    movq    %rax, %rcx
    shlq    $6, %rcx

    vmovupd (%r10, %rcx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rcx)

    incq    %rax
    jmp     .scale_vec

.scale_tail_start:
    movq    %r14, %rax
    andq    $7, %rax
    testq   %rax, %rax
    jz      .next_i

    movq    %r14, %rcx
    shrq    $3, %rcx
    shlq    $6, %rcx
    addq    %r10, %rcx

    movq    %r14, %rax
    andq    $7, %rax          # rax = n_rem

.scale_t:
    vmulsd  %xmm15, (%rcx), %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jg      .scale_t

.next_i:
    incq    %r11
    jmp     .outer_loop

.done:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

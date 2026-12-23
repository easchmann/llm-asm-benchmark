.section .text
.globl trmm
.type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    #   rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B
    movq    %rdi, %rbx        # m
    movq    %rsi, %rbp        # n
    movq    %rcx, %r12        # A
    movq    %r8,  %r13        # B

    # Save alpha scalar in xmm6, broadcast to ymm5 using register ops
    vmovapd %xmm0, %xmm6              # xmm6 = alpha (scalar, low 64 bits)
    vmovddup %xmm0, %xmm5             # xmm5 = [alpha, alpha]
    vinsertf128 $1, %xmm5, %ymm5      # ymm5 = [alpha, alpha, alpha, alpha]

    # Precompute m8 = m*8, n8 = n*8 (byte strides)
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r15        # r15 = m8
    movq    %rbp, %rax
    shlq    $3, %rax
    movq    %rax, %r10        # r10 = n8

    # Compute n4 = n/4, n_rem = n%4, store on stack
    movq    %rbp, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx              # rax = n4, rdx = n_rem
    subq    $16, %rsp
    movq    %rax, (%rsp)      # n4
    movq    %rdx, 8(%rsp)     # n_rem

    # Outer loop over i = 0 .. m-1
    xorq    %r14, %r14        # i = 0
.loop_i:
    cmpq    %r14, %rbx
    jge     .end_i

    # B_i = B + i*n8 (pointer to row i of B)
    movq    %r14, %r11
    imulq   %r10, %r11        # i * n8
    addq    %r13, %r11        # B_i

    # Initial pointers for k = i+1
    movq    %r14, %rdx
    shlq    $3, %rdx          # rdx = i*8
    movq    %r14, %r9
    incq    %r9               # k = i+1

    # A_ptr = A + k*m8 + i8
    movq    %r9, %rax
    imulq   %r15, %rax        # k * m8
    addq    %rdx, %rax        # + i8
    addq    %r12, %rax        # + A
    movq    %rax, %rsi        # rsi = A_ptr

    # B_k_ptr = B + k*n8
    movq    %r9, %rax
    imulq   %r10, %rax        # k * n8
    addq    %r13, %rax        # + B
    movq    %rax, %rdi        # rdi = B_k_ptr

    # Loop over column blocks (4 doubles = 32 bytes per block)
    xorq    %r8, %r8          # j_block = 0
.loop_j_block:
    movq    (%rsp), %rax      # n4
    cmpq    %r8, %rax
    jge     .end_j_block

    # chunk_count = min(4, n4 - j_block)
    movq    (%rsp), %rcx
    subq    %r8, %rcx
    cmpq    $4, %rcx
    jle     .got_chunk_count
    movq    $4, %rcx
.got_chunk_count:
    movq    %rcx, %rdx        # save chunk_count in rdx

    # block_offset = j_block * 32
    movq    %r8, %rax
    shlq    $5, %rax          # rax = block_offset

    # Load accumulators from B_i (diagonal contribution)
    vmovupd (%r11,%rax), %ymm0
    cmpq    $1, %rdx
    jle     .load_done1
    vmovupd 32(%r11,%rax), %ymm1
    cmpq    $2, %rdx
    jle     .load_done2
    vmovupd 64(%r11,%rax), %ymm2
    cmpq    $3, %rdx
    jle     .load_done3
    vmovupd 96(%r11,%rax), %ymm3
.load_done3:
.load_done2:
.load_done1:

    # Inner loop over k = i+1 .. m-1
.loop_k:
    cmpq    %r9, %rbx
    jge     .end_k

    # Load A[k,i] and broadcast
    vmovsd  (%rsi), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Multiply-add for each chunk in the block
    vmovupd (%rdi,%rax), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm0
    cmpq    $1, %rdx
    jle     .k_chunk_done
    vmovupd 32(%rdi,%rax), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm1
    cmpq    $2, %rdx
    jle     .k_chunk_done
    vmovupd 64(%rdi,%rax), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm2
    cmpq    $3, %rdx
    jle     .k_chunk_done
    vmovupd 96(%rdi,%rax), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm3
.k_chunk_done:

    # Advance pointers
    addq    %r15, %rsi        # A_ptr += m8
    addq    %r10, %rdi        # B_k_ptr += n8
    incq    %r9               # k++
    jmp     .loop_k

.end_k:
    # Scale by alpha and store results
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)
    cmpq    $1, %rdx
    jle     .store_done1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, 32(%r11,%rax)
    cmpq    $2, %rdx
    jle     .store_done2
    vmulpd  %ymm5, %ymm2, %ymm2
    vmovupd %ymm2, 64(%r11,%rax)
    cmpq    $3, %rdx
    jle     .store_done3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, 96(%r11,%rax)
.store_done3:
.store_done2:
.store_done1:

    # Next block
    addq    %rdx, %r8         # j_block += chunk_count
    jmp     .loop_j_block

.end_j_block:
    # Handle remainder columns (n % 4)
    movq    8(%rsp), %rcx     # n_rem
    testq   %rcx, %rcx
    jz      .end_remainder

    xorq    %rdx, %rdx        # remainder column index
.rem_col_loop:
    cmpq    %rdx, %rcx
    jge     .end_remainder

    # Byte offset of this column in the row
    movq    (%rsp), %rax      # n4
    shlq    $2, %rax          # n4*4
    addq    %rdx, %rax        # column index
    shlq    $3, %rax          # byte offset
    movq    %rax, %rsi        # save column offset

    # Load B[i][col]
    vmovsd  (%r11,%rsi), %xmm0

    # Recompute initial pointers for k = i+1
    movq    %r14, %r8
    incq    %r8               # k = i+1
    movq    %r8, %rax
    imulq   %r15, %rax        # k * m8
    movq    %r14, %r9
    shlq    $3, %r9           # i8
    addq    %r9, %rax
    addq    %r12, %rax
    movq    %rax, %r9         # A_ptr
    movq    %r8, %rax
    imulq   %r10, %rax        # k * n8
    addq    %r13, %rax
    movq    %rax, %rdi        # B_k_ptr

.rem_k_loop:
    cmpq    %r8, %rbx
    jge     .rem_k_done

    vmovsd  (%r9), %xmm4      # A[k,i]
    vmovsd  (%rdi,%rsi), %xmm7 # B[k][col]
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    %r15, %r9
    addq    %r10, %rdi
    incq    %r8
    jmp     .rem_k_loop

.rem_k_done:
    vmulsd  %xmm6, %xmm0, %xmm0   # scale by alpha
    vmovsd  %xmm0, (%r11,%rsi)    # store result

    incq    %rdx
    jmp     .rem_col_loop

.end_remainder:

    # Next i
    incq    %r14
    jmp     .loop_i

.end_i:
    # Clean up stack and restore registers
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm

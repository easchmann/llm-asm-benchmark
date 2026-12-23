.section .text
.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    movq    %rdi, %r15        # r15 = m (outer loop counter)
    movq    %rsi, %r14        # r14 = n
    movq    %rcx, %r13        # r13 = x (constant)
    movq    %r8,  %r12        # r12 = y
    movq    %r9,  %r11        # r11 = tmp
    movq    %rdx, %r10        # r10 = current row of A

    # Compute row stride in bytes: n * 8
    movq    %r14, %rbp
    shlq    $3, %rbp          # rbp = n * 8

    # Zero y[0..n-1] using vector stores (4 doubles per iteration)
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 0
    xorq    %rax, %rax                # index = 0
    movq    %r14, %rcx                # rcx = n
.Lzero_y_vec:
    cmpq    %rcx, %rax
    jge     .Lzero_y_scalar
    leaq    4(%rax), %rdx
    cmpq    %rcx, %rdx
    jg      .Lzero_y_scalar
    vmovupd %ymm0, (%r12,%rax,8)      # store 4 zeros
    addq    $4, %rax
    jmp     .Lzero_y_vec
.Lzero_y_scalar:
    cmpq    %rcx, %rax
    jge     .Lzero_y_done
    vmovsd  %xmm0, (%r12,%rax,8)      # store one zero
    incq    %rax
    jmp     .Lzero_y_scalar
.Lzero_y_done:

    # Outer loop over i = 0 .. m-1
.Louter_loop:
    testq   %r15, %r15
    jz      .Louter_done

    # ---- Compute tmp[i] = dot(A_row, x) ----
    vxorpd  %ymm1, %ymm1, %ymm1       # vector accumulator
    xorq    %rax, %rax                # j = 0
.Ldot_vec:
    cmpq    %r14, %rax
    jge     .Ldot_hsum
    leaq    4(%rax), %rdx
    cmpq    %r14, %rdx
    jg      .Ldot_hsum
    vmovupd (%r10,%rax,8), %ymm2      # load 4 elements of A_row
    vmovupd (%r13,%rax,8), %ymm3      # load 4 elements of x
    vmulpd  %ymm3, %ymm2, %ymm2       # multiply
    vaddpd  %ymm2, %ymm1, %ymm1       # accumulate
    addq    $4, %rax
    jmp     .Ldot_vec

.Ldot_hsum:
    # Horizontal sum of ymm1 -> xmm1 (low 64 bits)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1  # xmm1[0] = sum of all 4 lanes

.Ldot_scalar:
    cmpq    %r14, %rax
    jge     .Ldot_done
    vmovsd  (%r10,%rax,8), %xmm2      # load A_row[j]
    vmovsd  (%r13,%rax,8), %xmm3      # load x[j]
    vmulsd  %xmm3, %xmm2, %xmm2       # multiply
    vaddsd  %xmm2, %xmm1, %xmm1       # accumulate into scalar sum
    incq    %rax
    jmp     .Ldot_scalar

.Ldot_done:
    vmovsd  %xmm1, (%r11)             # store tmp[i] = tmp_i

    # ---- Update y += tmp_i * A_row ----
    vbroadcastsd %xmm1, %ymm2         # ymm2 = [tmp_i, tmp_i, tmp_i, tmp_i]
    xorq    %rax, %rax                # j = 0
.Lupdate_vec:
    cmpq    %r14, %rax
    jge     .Lupdate_scalar
    leaq    4(%rax), %rdx
    cmpq    %r14, %rdx
    jg      .Lupdate_scalar
    vmovupd (%r10,%rax,8), %ymm3      # load 4 elements of A_row
    vmulpd  %ymm2, %ymm3, %ymm3       # multiply by tmp_i
    vmovupd (%r12,%rax,8), %ymm4      # load current y values
    vaddpd  %ymm3, %ymm4, %ymm4       # add
    vmovupd %ymm4, (%r12,%rax,8)      # store back
    addq    $4, %rax
    jmp     .Lupdate_vec

.Lupdate_scalar:
    cmpq    %r14, %rax
    jge     .Lupdate_done
    vmovsd  (%r10,%rax,8), %xmm3      # load A_row[j]
    vmulsd  %xmm1, %xmm3, %xmm3       # multiply by tmp_i (xmm1 low 64 bits)
    vaddsd  (%r12,%rax,8), %xmm3, %xmm3 # add y[j]
    vmovsd  %xmm3, (%r12,%rax,8)      # store y[j]
    incq    %rax
    jmp     .Lupdate_scalar

.Lupdate_done:
    # Advance to next row
    addq    %rbp, %r10                # A_row += n*8
    addq    $8, %r11                  # tmp += 8
    decq    %r15                      # m--
    jnz     .Louter_loop

.Louter_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size atax, .-atax

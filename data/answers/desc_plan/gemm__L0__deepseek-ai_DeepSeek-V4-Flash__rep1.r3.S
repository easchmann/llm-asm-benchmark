    .text
    .globl gemm
    .type gemm, @function
gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Preserve essential values in callee-saved registers
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %rbp          # rbp = nj
    movq %rdx, %r12          # r12 = nk
    # Keep pointers in other callee-saved registers
    movq %rcx, %r13          # r13 = C base
    movq %r8, %r14           # r14 = A base
    movq %r9, %r15           # r15 = B base

    # i = 0 in rdi
    xorq %rdi, %rdi

.Li_loop:
    cmpq %rbx, %rdi
    jge .Ldone

    # Compute C row pointer: C + i*nj*8
    movq %rdi, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%r13,%rax), %rcx   # rcx = C row pointer

    # Compute A row pointer: A + i*nk*8
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq (%r14,%rax), %r8    # r8 = A row pointer

    # Phase A: C[i][j] *= beta for all j
    xorq %r9, %r9            # j = 0
    movq %rcx, %rdx          # C row pointer for scaling

    vbroadcastsd %xmm1, %ymm2   # beta broadcast

    # Vector loop: j+4 <= nj
.Lscale_vec:
    leaq 4(%r9), %rax
    cmpq %rax, %rbp
    jl .Lscale_tail

    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)

    addq $32, %rdx
    addq $4, %r9
    jmp .Lscale_vec

.Lscale_tail:
    cmpq %r9, %rbp
    jle .Lscale_done
.Lscale_scalar:
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rdx)
    addq $8, %rdx
    incq %r9
    cmpq %r9, %rbp
    jg .Lscale_scalar

.Lscale_done:

    # Phase B: k loop
    xorq %r10, %r10          # k = 0
    # Save C row pointer in r11 for reuse in inner loops
    movq %rcx, %r11

.Lk_loop:
    cmpq %r12, %r10
    jge .Lnext_i

    # Load alpha * A[i*nk + k]
    movsd (%r8), %xmm3
    mulsd %xmm0, %xmm3       # alpha * A
    vbroadcastsd %xmm3, %ymm3

    # Compute B pointer for this k: B + k*nj*8
    movq %r10, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    leaq (%r15,%rax), %rdx   # rdx = B + k*nj*8

    # Inner j loop: C[i][j] += alpha * A * B[k][j]
    xorq %r9, %r9            # j = 0

    # Use r11 as C row pointer, rdx as B pointer
    # Vector loop
.Lupdate_vec:
    leaq 4(%r9), %rax
    cmpq %rax, %rbp
    jl .Lupdate_tail

    vmovupd (%rdx), %ymm4    # B[k][j..j+3]
    vmulpd %ymm3, %ymm4, %ymm4 # * alpha*A
    vmovupd (%r11), %ymm5    # C[i][j..j+3]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11)

    addq $32, %r11
    addq $32, %rdx
    addq $4, %r9
    jmp .Lupdate_vec

.Lupdate_tail:
    cmpq %r9, %rbp
    jle .Lupdate_done
.Lupdate_scalar:
    movsd (%rdx), %xmm4
    mulsd %xmm3, %xmm4
    addsd (%r11), %xmm4
    movsd %xmm4, (%r11)
    addq $8, %r11
    addq $8, %rdx
    incq %r9
    cmpq %r9, %rbp
    jg .Lupdate_scalar

.Lupdate_done:
    # Advance A pointer for next k
    addq $8, %r8

    # Reset C row pointer for next k
    movq %rcx, %r11

    incq %r10                # k++
    jmp .Lk_loop

.Lnext_i:
    incq %rdi                # i++
    jmp .Li_loop

.Ldone:
    vzeroupper               # clear upper halves of ymm registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size gemm, .-gemm

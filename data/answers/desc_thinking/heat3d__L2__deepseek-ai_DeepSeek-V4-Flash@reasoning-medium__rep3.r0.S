/* heat3d.s - x86-64 implementation of heat3d (AT&T syntax) */
    .section .rodata
    .align 8
.LC_quarter:
    .double 0.25
.LC_eighth:
    .double 0.125

    .text
    .globl heat3d

/* Macro to perform one stencil pass from SRC to DST
   Assumes:
     r8 = n          (dimension)
     r9 = n-2        (loop upper bound)
     r12 = n^2 (for computing offsets? not used, we use r14)
     r13 = n*8       (byte offset for j +/- 1)
     r14 = n^2*8     (byte offset for i +/- 1)
     r15 = tsteps    (unused inside macro)
     rbx = step counter (unused inside macro)
     SRC = base pointer of source array
     DST = base pointer of destination array
   Uses xmm0-xmm7 for computation.
*/
.macro STENCIL_PASS src, dst
    # i loop: rdi = i (1 .. n-2)
    movq $1, %rdi
    movq %r14, %rdx   # i_offset_bytes = 1 * n^2 * 8
.Li_loop\@:
    cmpq %r9, %rdi
    jg .Lend_i\@

    # j loop: rsi = j (1 .. n-2)
    movq $1, %rsi
    movq %r13, %rax   # j_offset_bytes = 1 * n * 8
.Lj_loop\@:
    cmpq %r9, %rsi
    jg .Lend_j\@

    # base_byte = i_offset_bytes + j_offset_bytes
    movq %rdx, %rbp
    addq %rax, %rbp   # rbp = base_byte

    # k loop: rcx = k (1 .. n-2)
    movq $1, %rcx
.Lk_loop\@:
    cmpq %r9, %rcx
    jg .Lend_k\@

    # current byte offset = base_byte + k*8
    leaq (%rbp,%rcx,8), %r8

    # load current A[k]
    movsd (%src,%r8), %xmm0          # A[i][j][k]

    # load left and right neighbours
    movsd -8(%src,%r8), %xmm1        # A[i][j][k-1]
    movsd 8(%src,%r8), %xmm2         # A[i][j][k+1]

    # i+1 plane (offset +n^2*8)
    movq %r8, %r12
    addq %r14, %r12
    movsd (%src,%r12), %xmm3         # A[i+1][j][k]

    # i-1 plane (offset -n^2*8)
    movq %r8, %r12
    subq %r14, %r12
    movsd (%src,%r12), %xmm4         # A[i-1][j][k]

    # j+1 plane (offset +n*8)
    movq %r8, %r12
    addq %r13, %r12
    movsd (%src,%r12), %xmm5         # A[i][j+1][k]

    # j-1 plane (offset -n*8)
    movq %r8, %r12
    subq %r13, %r12
    movsd (%src,%r12), %xmm6         # A[i][j-1][k]

    # sum neighbours
    movsd %xmm1, %xmm7               # sum = left
    addsd %xmm2, %xmm7              # + right
    addsd %xmm3, %xmm7              # + i+1
    addsd %xmm4, %xmm7              # + i-1
    addsd %xmm5, %xmm7              # + j+1
    addsd %xmm6, %xmm7              # + j-1

    # scale sum by 0.125
    mulsd .LC_eighth(%rip), %xmm7

    # scale current by 0.25
    mulsd .LC_quarter(%rip), %xmm0

    # result = 0.25*current + 0.125*sum
    addsd %xmm7, %xmm0

    # store to destination
    movsd %xmm0, (%dst,%r8)

    # continue k loop
    incq %rcx
    jmp .Lk_loop\@
.Lend_k\@:

    # continue j loop
    addq %r13, %rax                 # j_offset += n*8
    incq %rsi
    jmp .Lj_loop\@
.Lend_j\@:

    # continue i loop
    addq %r14, %rdx                 # i_offset += n^2*8
    incq %rdi
    jmp .Li_loop\@
.Lend_i\@:
.endm

heat3d:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters in registers we control
    movq %rdi, %r15      # r15 = tsteps
    movq %rsi, %r8       # r8  = n
    movq %rdx, %r10      # r10 = A (source for first pass)
    movq %rcx, %r11      # r11 = B (destination for first pass)

    # Precompute byte offsets and loop bound
    # n2 = n*n
    movq %r8, %rax
    imulq %r8, %rax
    # n*8 (for j +/- 1)
    movq %r8, %r13
    shlq $3, %r13
    # n^2*8 (for i +/- 1)
    shlq $3, %rax
    movq %rax, %r14
    # n-2 (interior loop upper bound)
    movq %r8, %rax
    subq $2, %rax
    movq %rax, %r9

    # Step loop counter (rbx)
    xorl %ebx, %ebx      # step = 0

.Lstep_loop:
    cmpq %r15, %rbx
    jge .Ldone

    # Pass 1: B = stencil(A)
    STENCIL_PASS %r10, %r11

    # Pass 2: A = stencil(B)
    STENCIL_PASS %r11, %r10

    incq %rbx
    jmp .Lstep_loop

.Ldone:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size heat3d, .-heat3d

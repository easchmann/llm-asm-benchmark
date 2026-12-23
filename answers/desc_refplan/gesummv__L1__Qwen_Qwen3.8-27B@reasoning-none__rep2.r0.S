    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # alpha in xmm0, beta in xmm1
    #
    # We'll use:
    # rdi = n
    # rsi = A pointer (current row)
    # rdx = B pointer (current row)
    # rcx = tmp
    # r8 = x
    # r9 = y
    # r10 = i (row index)
    # r11 = j (column index)
    # rax = n & ~3 (vector portion length)
    # ymm2 = accumulator for A row sum
    # ymm3 = accumulator for B row sum
    # ymm4, ymm5 = temporaries

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save xmm0 and xmm1 since they contain alpha and beta
    # We need to preserve them across the computation
    movdqu xmm0, [rsp-16]
    movdqu xmm1, [rsp-32]
    # Actually, let's just use r14 and r15 for alpha and beta by copying
    # But we need to be careful with stack alignment

    # Let's restart with a cleaner approach
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    # Actually, let me write the real implementation properly
gesummv:
    # System V: rdi=n, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y
    # alpha in xmm0, beta in xmm1

    # Save callee-saved registers we'll use
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # We need to save xmm0 (alpha) and xmm1 (beta) because we'll clobber them
    # in the vector operations. Let's store them on the stack.
    # Current stack: rbp at [rbp], rbx at [rbp-8], r12 at [rbp-16],
    #               r13 at [rbp-24], r14 at [rbp-32], r15 at [rbp-40]
    # We need 32 bytes for two 128-bit xmm registers
    # Let's adjust: we'll use [rbp-48] and [rbp-64]

    subq $32, %rsp

    # Save alpha (xmm0) and beta (xmm1)
    movups [rbp-48], xmm0
    movups [rbp-64], xmm1

    # Set up row pointer
    movq %rdx, %r12    # B matrix base
    movq %rsi, %r13    # A matrix base
    movq %rcx, %r14    # tmp pointer
    movq %r8,  %r15    # x pointer
    movq %rdi, %rbx    # n

    # Outer loop: for i = 0; i < n; i++
    # We'll use r10 as the row counter
    xorl %r10d, %r10d

    .Lrow_loop:
    # Compute rax = n & ~3 for vector part
    movq %rbx, %rax
    andq $-4, %rax     # rax = n & ~3

    # Initialize accumulators
    vpxor ymm2, ymm2, ymm2    # ymm2 = 0 (A sum)
    vpxor ymm3, ymm3, ymm3    # ymm3 = 0 (B sum)

    # Pointers to current rows
    movq %r13, %r12b  # Oops, let me fix register usage
    # Let me use r12 for A row pointer, r13 for B row pointer... 
    # Actually, let me restructure:
    # r12 = A base (original), r13 = B base (original)
    # We compute row offsets each time

    # For row i, A row starts at A + i*n*8
    # Let me just compute offsets

    # Vector part: process 4 doubles at a time
    # j from 0 to (n & ~3), step 4
    xorl %r11d, %r11d    # j = 0

    .Lvec_loop:
    # If j < rax (vector portion)
    cmpq %rax, %r11
    jge .Lvec_done

    # Compute offset: j*8
    movq %r11, %rax
    leaq (, %rax, 8), %rax    # rax = j*8

    # Load x[j..j+3]
    vmovupd (%r15, %rax), ymm4

    # A row: A_base + i*n*8 + j*8
    # We need A_base + i*n*8 + j*8
    # Let me precompute A_row_ptr and B_row_ptr
    # A_row_ptr = r12 + i*n*8
    # B_row_ptr = r13 + i*n*8

    # Actually, I realize I should compute the row pointers more carefully.
    # Let me redo this with clearer register assignments.

    # Let me scrap and redo with better register planning.
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

gesummv:
    pushq %rbp
    movq %rsp, %rbp
    subq $48, %rsp          # space for saving xmm0, xmm1 and some scratch

    # Save alpha and beta
    movaps [rbp-8],  xmm0   # alpha
    movaps [rbp-24], xmm1   # beta

    # Register assignments:
    # %rdi = n, %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y
    # %rbx = n (copy)
    # %r12 = A base
    # %r13 = B base  
    # %r14 = tmp
    # %r15 = x
    # %rax = row_ptr_A_offset helper / j*8
    # %rcx = tmp (already)
    # %r9  = y
    # %r10 = i
    # %r11 = j
    # %rax = n & ~3

    movq %rdi, %rbx       # n
    movq %rsi, %r12       # A
    movq %rdx, %r13       # B
    # %rcx is tmp, %r8 is x, %r9 is y
    movq %r8,  %r15       # x

    xorl %r10d, %r10d     # i = 0

.Louter:
    # For row i
    # Compute row offset in bytes: i * n * 8
    movq %rbx, %rax
    mulq %r10             # rax:rdx = n * i (64-bit)
    movq %rax, %rax       # rax = n * i
    leaq (, %rax, 8), %rax   # rax = n * i * 8 = row byte offset

    # A row pointer = r12 + row_offset
    # B row pointer = r13 + row_offset

    # Accumulators
    vpxor ymm2, ymm2, ymm2    # A sum
    vpxor ymm3, ymm3, ymm3    # B sum

    # Vector portion: j from 0 to (n & ~3) step 4
    movq %rbx, %r14         # r14 will hold n & ~3... wait, I need tmp
    # Let me use %r14 = tmp, %r15 = x. I need another register for n&~3.
    # Let's use %rax for n&~3 initially, but I'm using it for row offset.
    # Let me save row offset differently.

    # Actually, let me compute row offset and store pointers
    movq %rbx, %rax
    imulq %r10, %rax        # rax = n * i
    leaq (, %rax, 8), %rax  # rax = row byte offset

    movq %r12, %rbx         # rbx = A + row_offset... no wait
    leaq (%r12, %rax), %rbx   # rbx = A_row_ptr
    leaq (%r13, %rax), %r14  # r14 = B_row_ptr

    # Now: rbx = A row ptr, r14 = B row ptr, r15 = x
    # n & ~3:
    movq %rdi, %rax         # rax = n
    andq $-4, %rax          # rax = n & ~3

    xorl %r11d, %r11d       # j = 0

.Lvec:
    cmpq %rax, %r11
    jge .Lvec_done

    # offset = j * 8
    movq %r11, %rax
    leaq (, %rax, 8), %rax  # rax = j*8

    # Load x[j..j+3]
    vmovupd (%r15, %rax), ymm4

    # Load A row[j..j+3]
    vmovupd (%rbx, %rax), ymm5
    vmulpd ymm4, ymm5, ymm5
    vaddpd ymm5, ymm2, ymm2

    # Load B row[j..j+3]
    vmovupd (%r14, %rax), ymm5
    vmulpd ymm4, ymm5, ymm5
    vaddpd ymm5, ymm3, ymm3

    addq $4, %r11
    jmp .Lvec

.Lvec_done:
    # Reduce ymm2 and ymm3 to scalars
    # ymm2 = [a0+a2, a1+a3, a4+a6, a5+a7] after reduction? No.
    # ymm2 has 4 doubles: lane 0,1,2,3. Sum them.
    # Add upper 128-bit to lower
    vextractf128 xmm4, ymm2, 1
    vaddpd xmm4, xmm2, xmm2   # xmm2 = [l0+l2, l1+l3] where l0,1 are lower, l2,3 are upper... 
    
    # Wait, ymm2 = [d0, d1, d2, d3] (4 doubles, 256 bits)
    # Lower xmm = [d0, d1], upper xmm = [d2, d3]
    # After vaddpd: xmm2 = [d0+d2, d1+d3]
    vextractf128 xmm4, ymm2, 1
    vaddpd xmm4, xmm2, xmm2

    # Now xmm2 = [d0+d2, d1+d3]. Add them:
    # Shuffle to put d1+d3 into lower position
    movhlps xmm4, xmm2       # xmm4 = [d1+d3, d1+d3]
    vaddpd xmm4, xmm2, xmm2  # xmm2 low = (d0+d2) + (d1+d3) = sum

    # Do same for ymm3
    vextractf128 xmm4, ymm3, 1
    vaddpd xmm4, xmm3, xmm3
    movhlps xmm4, xmm3
    vaddpd xmm4, xmm3, xmm3

    # Now xmm2 = A sum (vector part), xmm3 = B sum (vector part)

    # Scalar part: j from (n & ~3) to n-1
    # j starts at n & ~3
    movq %rdi, %rax
    andq $-4, %rax          # rax = n & ~3, also the starting j for scalar

.Lscalar:
    cmpq %rbx, %rax         # compare j (rax) with n (rbx)
    jge .Lscalar_done

    # offset = rax * 8
    leaq (, %rax, 8), %r11  # r11 = j*8

    # A[i][j] = *(A_row + j*8)
    vmovsd (%rbx, %r11), xmm4
    vmovsd (%r15, %r11), xmm5
    vmulpd xmm4, xmm5, xmm5
    vaddsd xmm5, xmm2, xmm2

    # B[i][j]
    vmovsd (%r14, %r11), xmm4
    vmovsd (%r15, %r11), xmm5
    vmulpd xmm4, xmm5, xmm5
    vaddsd xmm5, xmm3, xmm3

    addq $1, %rax
    jmp .Lscalar

.Lscalar_done:
    # xmm2 = total A sum for row i
    # xmm3 = total B sum for row i

    # tmp[i] = xmm2
    movq %r10, %rax
    leaq (, %rax, 8), %rax
    movsd xmm2, (%rcx, %rax)

    # y[i] = alpha * xmm2 + beta * xmm3
    # Load alpha and beta
    movaps xmm4, [rbp-8]     # alpha
    movaps xmm5, [rbp-24]    # beta

    vmulpd xmm4, xmm2, xmm4  # alpha * A_sum
    vmulpd xmm5, xmm3, xmm5  # beta * B_sum
    vaddpd xmm5, xmm4, xmm4  # result

    movsd xmm4, (%r9, %rax)  # y[i]

    # Next row
    incq %r10
    cmpq %rbx, %r10
    jl .Louter

    vzeroupper
    leave
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack, "", @progbits

.globl gemm
.text

gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store loop bounds in callee-saved registers
    movq %rdi, %r13          # ni
    movq %rsi, %r14          # nj
    movq %rdx, %r15          # nk

    # Preserve pointers
    movq %rcx, %rbx          # C
    movq %r8, %rbp           # A
    movq %r9, %r12           # B

    # Move alpha and beta to scratch xmm regs
    vmovapd %xmm0, %xmm2     # alpha
    vmovapd %xmm1, %xmm3     # beta

    # Compute row strides in bytes (8 bytes per double)
    movq %r14, %rax          # nj
    shlq $3, %rax            # *8
    movq %rax, %r10          # r10 = nj*8 = C row stride = B row stride

    movq %r15, %rax          # nk
    shlq $3, %rax            # *8
    movq %rax, %r11          # r11 = nk*8 = A row stride

    # Outer loop over i (0..ni-1)
    xorq %rcx, %rcx          # i = 0
.Li_loop:
    cmpq %r13, %rcx
    jge .Ldone_i

    # Compute C row pointer = C + i*C_row_stride
    movq %rbx, %rax
    imulq %r10, %rcx
    addq %rcx, %rax
    # also reset i for next iteration later (we saved it in rcx, but we still need it)
    # We can recover i from rcx - but we need it later, so we'll use another register
    # Simpler: compute row pointer in r8 (temporary) and keep i in rcx.
    movq %rax, %r8           # r8 = C_row

    # Compute A row pointer = A + i*A_row_stride
    movq %rbp, %rax
    imulq %r11, %rcx
    addq %rcx, %rax
    movq %rax, %r9           # r9 = A_row

    # Phase 1: beta * C[i][j] for all j (vectorised with AVX)
    xorq %rdx, %rdx          # j = 0
    # Vector main loop: process 4 doubles at a time
    cmpq %r14, %rdx
    jge .Lbeta_tail_loop
    # Check if at least 4 elements remain
.Lbeta_vec_loop:
    leaq -4(%r14), %rax
    cmpq %rax, %rdx
    jg .Lbeta_tail_loop      # if j > nj-4, go to tail

    vbroadcastsd %xmm3, %ymm0   # beta in all lanes
    vmovupd (%r8,%rdx,8), %ymm1 # load 4 C values
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rdx,8) # store back
    addq $4, %rdx
    jmp .Lbeta_vec_loop

.Lbeta_tail_loop:
    cmpq %r14, %rdx
    jge .Lbeta_done
    # scalar tail
    movsd (%r8,%rdx,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%r8,%rdx,8)
    incq %rdx
    jmp .Lbeta_tail_loop

.Lbeta_done:
    # Phase 2: for each k
    xorq %r15, %r15          # k = 0 (we must not reuse outer i counter, we still need i in rcx)
    # But r15 was holding nk originally; we saved nk into another reg? Let's adjust:
    # We still have nk in r15 before we start overwriting, so save it first.
    # Actually we already used r15 as nk, but now we need it as loop counter.
    # Better: use another register for k counter, e.g., rsi (which was original nj, but already saved).
    # Let's use rsi as k counter; nj is saved in r14.
    movq %r15, %rsi          # k = 0 ; r15 still holds nk, we can leave it.
    # But we need to restore r15 later? It's callee-saved, we push it.
    # We'll just keep using r15 for nk and use another reg for k.
    # Simpler: use rsi for k.

    xorq %rsi, %rsi          # k = 0

.Lk_loop:
    cmpq %r15, %rsi          # compare k with nk (r15)
    jge .Ldone_k

    # compute a_val = alpha * A_row[k]
    movsd (%r9,%rsi,8), %xmm0
    mulsd %xmm2, %xmm0       # alpha * A[i][k]

    # B row pointer = B + k*B_row_stride
    movq %r12, %rax
    imulq %r10, %rsi         # rsi = k*B_row_stride (careful, we need to keep k)
    # but rsi is k, we just overwrote it. So we need to save k first.
    # We'll use a temporary reg for the multiplication.
    movq %rsi, %rdi          # save original k
    imulq %r10, %rsi         # now rsi = k*stride (modifies k)
    movq %r12, %rax
    addq %rsi, %rax          # rax = B + k*stride
    movq %rdi, %rsi          # restore k from saved value
    # now rax = B_row

    # Inner loop over j, vectorised
    xorq %rdx, %rdx          # j = 0
    vbroadcastsd %xmm0, %ymm6 # alpha*A[i][k] in all lanes

.Lj_vec_loop:
    leaq -4(%r14), %rdi
    cmpq %rdi, %rdx
    jg .Lj_tail_loop         # if j > nj-4, go tail

    vmovupd (%r8,%rdx,8), %ymm4      # C[i][j..j+3]
    vmovupd (%rax,%rdx,8), %ymm5     # B[k][j..j+3]
    vfmadd231pd %ymm6, %ymm5, %ymm4  # C += alpha*A[i][k] * B[k][j]
    vmovupd %ymm4, (%r8,%rdx,8)      # store back
    addq $4, %rdx
    jmp .Lj_vec_loop

.Lj_tail_loop:
    cmpq %r14, %rdx
    jge .Ldone_j

    movsd (%r8,%rdx,8), %xmm4        # C[i][j]
    movsd (%rax,%rdx,8), %xmm5       # B[k][j]
    mulsd %xmm0, %xmm5               # alpha*A[i][k]*B[k][j]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r8,%rdx,8)
    incq %rdx
    jmp .Lj_tail_loop

.Ldone_j:
    incq %rsi                     # k++
    jmp .Lk_loop

.Ldone_k:
    # Done with this i
    incq %rcx                     # i++
    jmp .Li_loop

.Ldone_i:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.text
.globl spmv
.type spmv, @function

# Arguments (System V AMD64 ABI):
#   rdi: long nrows
#   rsi: long ncols
#   rdx: const long *rowptr
#   rcx: const long *col
#   r8:  const double *val
#   r9:  const double *x
#   stack (8(%rsp) on entry): double *y

spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r11          # r11 = y (loaded after 5 pushes -> 40 bytes + 8 = 48)

    xorl    %eax, %eax              # i = 0

.Lrow_loop:
    cmpq    %rdi, %rax
    jge     .Ldone

    movq    (%rdx,%rax,8), %r10     # r10 = rowptr[i]
    movq    8(%rdx,%rax,8), %r12    # r12 = rowptr[i+1]

    xorpd   %xmm0, %xmm0            # sum = 0.0

    cmpq    %r12, %r10
    jge     .Lrow_done

    leaq    (%rcx,%r12,8), %r15     # r15 = &col[rowptr[i+1]] (end ptr for col)
    leaq    (%rcx,%r10,8), %r14     # r14 = current col pointer
    # val pointer corresponding to current position:
    # val is indexed by the same positions rowptr[i] .. rowptr[i+1]-1
    leaq    (%r8,%r10,8), %r13      # r13 = current val pointer

    # Align r14 (col pointer) to 32-byte boundary
    movq    %r14, %rbx
    andq    $31, %rbx
    jz      .Lcol_aligned

.Lalign_loop:
    cmpq    %r15, %r14
    jge     .Lrow_done
    movq    (%r14), %rax            # careful: rax is loop idx! Don't clobber.
    # BUG: rax holds the loop index. Use a different scratch register.
    # Let's fix this properly below.

# ---- REWRITTEN PROPERLY FROM HERE (fixing register allocation) ----

# Revised register plan:
#   rdi: nrows
#   rsi: ncols
#   rdx: rowptr
#   rcx: col
#   r8:  val base
#   r9:  x
#   r11: y
#   rax: i (row index)
#   rbx: scratch (col index)
#   r10: rowptr[i]
#   r12: rowptr[i+1] / scratch
#   r13: current val pointer
#   r14: current col pointer
#   r15: end pointer for col

# Since the above got tangled, let's just write the whole function cleanly.

.text
.globl spmv
.type spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r11          # y

    xorl    %eax, %eax              # i = 0

.Lrow_loop:
    cmpq    %rdi, %rax
    jge     .Ldone

    movq    (%rdx,%rax,8), %r10     # start = rowptr[i]
    movq    8(%rdx,%rax,8), %r12    # end   = rowptr[i+1]

    xorpd   %xmm0, %xmm0            # sum = 0.0

    cmpq    %r12, %r10
    jge     .Lrow_done

    leaq    (%rcx,%r12,8), %r15     # end ptr for col
    leaq    (%rcx,%r10,8), %r14     # cur col ptr
    leaq    (%r8,%r10,8), %r13      # cur val ptr

    # Align r14 to 32B
    movq    %r14, %rbx
    andq    $31, %rbx
    jz      .Lcol_aligned

.Lalign_loop:
    cmpq    %r15, %r14
    jge     .Lrow_done
    movq    (%r14), %rbx            # col idx
    movsd   (%r13), %xmm1           # val
    mulsd   (%r9,%rbx,8), %xmm1     # val * x[col]
    addsd   %xmm1, %xmm0
    addq    $8, %r14
    addq    $8, %r13
    movq    %r14, %rbx
    andq    $31, %rbx
    jnz     .Lalign_loop

.Lcol_aligned:
    # Vector loop: 4 elements (32 bytes) at a time
    leaq    -32(%r15), %r12         # limit for vector loop

.Lvec_loop:
    cmpq    %r12, %r14
    ja      .Lscalar_loop

    vmovdqu (%r14), %ymm4           # 4 col indices (64-bit each)
    vmovupd (%r13), %ymm1           # 4 vals

    # Gather x[col[i]] for 4 indices manually
    vpextrq $0, %xmm4, %rbx
    movsd   (%r9,%rbx,8), %xmm5
    vpextrq $1, %xmm4, %rbx
    movsd   (%r9,%rbx,8), %xmm6
    vpunpcklqdq %xmm6, %xmm5, %xmm5

    vextracti128 $1, %ymm4, %xmm7
    vpextrq $0, %xmm7, %rbx
    movsd   (%r9,%rbx,8), %xmm6
    vpextrq $1, %xmm7, %rbx
    movsd   (%r9,%rbx,8), %xmm7
    vpunpcklqdq %xmm7, %xmm6, %xmm6

    vinserti128 $1, %xmm6, %ymm5, %ymm5

    vmulpd  %ymm1, %ymm5, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r14
    addq    $32, %r13
    jmp     .Lvec_loop

.Lscalar_loop:
    cmpq    %r15, %r14
    jge     .Lrow_done
    movq    (%r14), %rbx            # col idx
    movsd   (%r13), %xmm1
    mulsd   (%r9,%rbx,8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r14
    addq    $8, %r13
    jmp     .Lscalar_loop

.Lrow_done:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    movsd   %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits

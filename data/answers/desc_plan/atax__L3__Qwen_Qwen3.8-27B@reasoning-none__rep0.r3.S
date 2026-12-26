# AT&T syntax, x86-64 Linux, System V calling convention
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp

    .text
    .globl atax
    .p2align 4

atax:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi,   %rbx      # rbx = m
    movq    %rsi,   %r12      # r12 = n
    movq    %rdx,   %r13      # r13 = A
    movq    %rcx,   %r14      # r14 = x
    movq    %r8,    %r15      # r15 = y
    movq    %r9,    %r10      # r10 = tmp

    testq   %rbx, %rbx
    jz      .Latax_done
    testq   %r12, %r12
    jz      .Latax_done

    # ===== Zero out y (n elements) =====
    xorps   %xmm0, %xmm0      # xmm0 = 0.0
    movq    %r12, %r11        # r11 = n
    movq    %r15, %rax        # rax = y
    shrq    $1, %r11
.Lzero_vec:
    testq   %r11, %r11
    jle     .Lzero_tail
    movupd  %xmm0, (%rax)
    addq    $16, %rax
    decq    %r11
    jmp     .Lzero_vec
.Lzero_tail:
    movq    %r12, %r11
    andq    $1, %r11
    testq   %r11, %r11
    jz      .Lstep1_outer
.Lzero_tail_loop:
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    decq    %r11
    jnz     .Lzero_tail_loop

    # ===== Step 1: u = A*x, stored in tmp (size m) =====
    xorq    %r11, %r11        # r11 = i
.Lstep1_outer:
    cmpq    %rbx, %r11
    jge     .Lstep2_outer
    # i = r11, compute A row start
    imulq   %r12, %r11, %rax  # rax = i * n
    leaq    (%r13, %rax, 8), %rax  # rax = &A[i*n]
    # Dot product of A row i with x
    pushq   %r11              # save i
    xorps   %xmm0, %xmm0      # acc = 0
    movq    %r12, %r11        # r11 = n
    movq    %r11, %rcx        # rcx = n for tail calc
    shrq    $1, %r11          # r11 = n/2
.Ls1_vec:
    testq   %r11, %r11
    jle     .Ls1_tail
    movupd  (%rax), %xmm1
    addq    $16, %rax
    movupd  (%r14), %xmm2
    addq    $16, %r14
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    decq    %r11
    jmp     .Ls1_vec
.Ls1_tail:
    movq    %rcx, %r11
    andq    $1, %r11
    testq   %r11, %r11
    jz      .Ls1_store
.Ls1_tail_loop:
    movsd   (%rax), %xmm1
    addq    $8, %rax
    movsd   (%r14), %xmm2
    addq    $8, %r14
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    decq    %r11
    jnz     .Ls1_tail_loop
.Ls1_store:
    popq    %r11              # recover i
    movsd   %xmm0, (%r10, %r11, 8)
    incq    %r11
    jmp     .Lstep1_outer

    # ===== Step 2: y = A^T * u =====
    # y initialized to 0 already
.Lstep2_outer:
    cmpq    %rbx, %r11
    jge     .Latax_done
    # i = r11
    movsd   (%r10, %r11, 8), %xmm1
    # Broadcast scalar to both lanes of xmm1 using shuffle
    shufpd  $0, %xmm1, %xmm1  # [v0, v0] -> both lanes get element 0? 
    # Actually shufpd $0 is [2,3,0,1] which doesn't broadcast.
    # Let's use a different approach: just do two scalar multiplies/adds
    # Or use: movhpd/movlpd trick, or just handle tail the same way.
    # Simplest: treat the vector loop as two independent scalar accumulations
    # per pair. But we want to keep the vector structure.
    # Let's reload the broadcast properly:
    # movsd loads only low 64 bits. The high bits are undefined or preserved?
    # In SSE2, movsd only affects the low 64 bits.
    # So we need to explicitly set both.
    # Use shufpd with the right mask. 
    # shufpd imm8: bits[7:6] select src3:2, bits[5:4] select src3:2 for bits[15:8], etc.
    # To broadcast element 0 to both positions: 
    #   destination[3:0] = source[1:0] -> imm bits[7:6] = 00
    #   destination[15:8] = source[1:0] -> imm bits[5:4] = 00
    #   destination[31:16] = source[1:0] -> imm bits[3:2] = 00
    #   destination[63:32] = source[1:0] -> imm bits[1:0] = 00
    # So imm8 = 0x00? No. 
    # Let's look at Intel manual: 
    # shufpd: 
    #   imm8[7:6] -> element 3 of dest = element of src specified
    #   imm8[5:4] -> element 2 of dest
    #   imm8[3:2] -> element 1 of dest
    #   imm8[1:0] -> element 0 of dest
    # Each 2-bit field: 00=0, 01=1, 10=2, 11=3
    # We want element 0 of dest = element 0 of src -> imm[1:0]=00
    # We want element 1 of dest = element 0 of src -> imm[3:2]=00
    # We want element 2 of dest = element 0 of src -> imm[5:4]=00
    # We want element 3 of dest = element 0 of src -> imm[7:6]=00
    # So imm8 = 0.
    # But wait, if imm8=0, then all elements come from source element 0.
    # So:
    shufpd  $0, %xmm1, %xmm1  # This should broadcast element 0 to all 4 (2 double) lanes

    imulq   %r12, %r11, %rax
    leaq    (%r13, %rax, 8), %rax
    pushq   %r11              # save i
    movq    %r12, %r11        # r11 = n
    movq    %r11, %rcx
    shrq    $1, %r11
.Ls2_vec:
    testq   %r11, %r11
    jle     .Ls2_tail
    movupd  (%rax), %xmm2
    addq    $16, %rax
    mulpd   %xmm2, %xmm1      # xmm2 = A_row[0..1] * u[i]
    movupd  (%r15), %xmm3
    addpd   %xmm3, %xmm2
    movupd  %xmm2, (%r15)
    addq    $16, %r15
    decq    %r11
    jmp     .Ls2_vec
.Ls2_tail:
    movq    %rcx, %r11
    andq    $1, %r11
    testq   %r11, %r11
    jz      .Ls2_next
.Ls2_tail_loop:
    movsd   (%rax), %xmm2
    addq    $8, %rax
    mulsd   %xmm1, %xmm2
    movsd   (%r15), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r15)
    addq    $8, %r15
    decq    %r11
    jnz     .Ls2_tail_loop
.Ls2_next:
    popq    %r11
    incq    %r11
    jmp     .Lstep2_outer

.Latax_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

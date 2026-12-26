# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention:
#   rdi = n (long)
#   rsi = L (const double *)
#   rdx = x (const double *)
#   rcx = y (double *)
#
# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
# L is n x n row-major, only lower triangle used.

    .text
    .globl trmv
    .type  trmv, @function

trmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # n
    movq    %rsi, %r15          # L
    movq    %rdx, %r12          # x
    movq    %rcx, %r13          # y

    testq   %r14, %r14
    je      .Lfinish

    xorl    %esi, %esi          # i = 0

.Lrow_loop:
    # i is in esi (32-bit, zero-extended to 64-bit for address calc)

    # Compute row_base = L + i * n * 8
    movslq  %esi, %rax          # rax = i (sign-extended, but i >= 0 so fine)
    imulq   %r14, %rax          # rax = i * n
    shlq    $3, %rax            # rax = i * n * 8 (byte offset)
    addq    %r15, %rax          # rax = &L[i][0]

    # Inner loop: j = 0 to i
    # Accumulate in xmm0
    xorps   %xmm0, %xmm0        # sum = 0.0
    xorl    %ecx, %ecx          # j = 0

    # We need to compare j <= i, i.e., ecx <= esi
    # Loop while ecx <= esi

.Lcol_loop:
    # Load L[i][j] = *(double*)(rax + ecx*8)
    movl    %ecx, %eax
    # We need 64-bit offset: ecx * 8
    # Use lea or imul
    # offset = ecx * 8
    # rax has row_base, we need row_base + ecx*8
    # Let's compute: leaq or just add
    # Temporarily save row_base in rbx
    # Actually, let's use a different approach:
    # ptr = rax + ecx*8
    # We can do: lea with scaling? In AT&T: lea (rax, rcx, 8), %r8
    # But we don't have enough regs. Let's use:
    #   movq rax, rbx (save row base)
    #   then compute offset
    
    # Actually simpler: 
    #   ptr = rax + ecx*8
    #   We can do: movq (%rax, %rcx, 8), ... but rcx needs to be 64-bit.
    #   Since ecx is 32-bit and j <= n-1, and n is long, j fits in 32-bit if n < 2^32.
    #   Let's use rcx as the 64-bit version.

    # Let's reload: use rcx as j (64-bit)
    # Actually, let me just use 64-bit registers throughout for clarity.

    # I'll restructure to use 64-bit loop counters.

    # Restart inner loop with 64-bit:
    # Let me redo.

    # Save row_base in rbx
    movq    %rax, %rbx          # rbx = row_base = &L[i][0]
    
    # j is in ecx, but let's promote to rcx
    movslq  %esi, %r8           # r8 = i (for comparison)
    
    # We'll use rcx as j (64-bit)
    # ecx is 0, so rcx is 0 (upper 32 bits zeroed by xorl %ecx)
    
    # Loop: while rcx <= r8
    # Load L[i][j]: *(double*)(rbx + rcx*8)
    # Load x[j]: *(double*)(r12 + rcx*8)
    
.Lcol_loop_64:
    # Load L[i][j]
    movsd   (%rbx, %rcx, 8), %xmm1
    # Load x[j]
    movsd   (%r12, %rcx, 8), %xmm2
    # Multiply
    mulpd   %xmm2, %xmm1
    # Add to accumulator
    addsd   %xmm1, %xmm0
    
    # Increment j
    incq    %rcx
    # Compare: continue while rcx <= r8
    cmpq    %r8, %rcx
    jle     .Lcol_loop_64

    # Store y[i]
    # y[i] is at r13 + esi*8
    # esi is i (32-bit)
    movslq  %esi, %r9
    movsd   %xmm0, (%r13, %r9, 8)

    # Increment i
    incl    %esi
    cmpl    %esi, %esi          # no, compare esi with n
    # n is in r14 (64-bit), esi is 32-bit
    # Compare: if esi < n, continue
    movslq  %esi, %r10
    cmpq    %r14, %r10
    jl      .Lrow_loop

.Lfinish:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

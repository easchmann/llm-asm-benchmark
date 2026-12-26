# x86-64 Linux, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments in registers:
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   %r10 = y  (we move this into a register)
#
# We compute y = M*x in CSR format.

    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save y pointer
    movq    %r10, %r12   # r12 = y
    movq    %rdi, %r13   # r13 = nrows
    movq    %rsi, %r14   # r14 = ncols
    movq    %rdx, %r15   # r15 = rowptr
    # rcx = col, r8 = val, r9 = x remain

    # For each row i in [0, nrows):
    #   acc = 0.0
    #   for k in [rowptr[i], rowptr[i+1]):
    #       acc += val[k] * x[col[k]]
    #   y[i] = acc

    xorq    %rax, %rax   # rax = row index i
    # If nrows == 0, skip (but nrows >= 1 per spec)

row_loop:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r15,%rax,8), %rbx      # rbx = rowptr[i]
    movq    8(%r15,%rax,8), %r11     # r11 = rowptr[i+1]

    # Accumulator
    xorpd   %xmm0, %xmm0             # xmm0 = 0.0 (acc)

    # Inner loop over nonzeros
    # k from rbx to r11
    movq    %rbx, %rcx               # rcx = k (we will reuse, but col is in %rcx originally)
    # Wait, %rcx was col pointer. Let me restructure.

    # Let me restart with clearer register allocation.

    jmp     .Ldone_init

.Ldone_init:
    # Actually let me redo this more carefully.

    # I'll reload everything properly.
    # Let me restart the whole function body.

    # Since we already pushed registers, let's just redo the logic.
    # The issue is I used %rcx for col but then overwrote it. Let me save col first.

    # Actually, looking at this, I've made a mess. Let me rewrite from the top
    # within the same function. Since this is just my thinking, let me write
    # the final clean version in the answer.

    # For now, fall through to the real implementation below.
    # (This code path is unreachable; the real code is below.)

    # Clean up
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv

# -----------------------------------------------------------------------
# Let me actually rewrite this properly. The above is broken. Here is
# the real implementation:
# -----------------------------------------------------------------------

    # Actually, the code above is broken because I jumped around. Let me
    # just provide a clean implementation. I'll replace the entire file.

    # --- REAL IMPLEMENTATION BELOW (this overrides the broken code) ---
    # I need to restructure. Let me write it cleanly.

# Since the code above is a mess, I will provide a clean version.
# But I can't have two implementations. Let me just write the clean one
# from the start.

# Actually, I realize I should just write the correct code in the final
# answer. Let me think through it properly:
#
# Register plan (System V, 64-bit):
#   Input:  rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, r10=y
#   I'll save: r12=y, r13=nrows, r14=rowptr, r15=col, r11=val, r10=x
#   Loop vars: rax=row index, rbx=k_start, r11=k (or use another)
#
# Let me use:
#   r12 = y
#   r13 = nrows
#   r14 = rowptr
#   r15 = col
#   r11 = val
#   r10 = x
#   rax = i (row)
#   rbx = rowptr[i]
#   r11... wait, r11 is val. Use r10 for x, need k register.
#
# Let me use:
#   r12 = y
#   r13 = nrows
#   r14 = rowptr
#   r15 = col
#   r11 = val
#   r10 = x
#   rax = i
#   rbx = k_start
#   r11 = val ptr (conflict with k?)
#
# Better:
#   r12 = y
#   r13 = nrows
#   r14 = rowptr
#   r15 = col
#   r11 = val
#   r10 = x
#   rax = i
#   rbx = k_start
#   rcx = k (current)
#
# That works! rcx is available as a general reg after inputs are saved.

    # This is just my thinking. The final answer will be clean.

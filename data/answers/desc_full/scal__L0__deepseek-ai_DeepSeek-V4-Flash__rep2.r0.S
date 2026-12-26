    .text
    .globl scal
    .type scal, @function
scal:
    # System V: rdi = n, xmm0 = a, rsi = x
    # We will use AVX for 4-wide processing (if available) but fallback to SSE2 for scalar/2-wide
    # Since we can't detect runtime CPU, we'll use a simple loop with SSE2 2-way unroll.
    # For simplicity, we'll process in chunks of 2 doubles (16 bytes) using SSE2.

    # Check if n >= 2
    cmp $2, %rdi
    jl  .Lscalar_loop

    # Align pointer? Not required for correctness, but we can do unaligned loads.
    # We'll process pairs until less than 2 remaining.
    mov %rdi, %rcx          # copy n
    shr $1, %rcx            # number of pairs (n/2)
    test %rcx, %rcx
    jz  .Lscalar_loop       # if zero pairs, go scalar

    # Broadcast a into both lanes of xmm1
    movsd %xmm0, %xmm1
    movddup %xmm1, %xmm1    # duplicate scalar to both lanes (SSE3, but we can use unpcklpd if needed; but ddup is fine)

    # Loop over pairs
.Lpair_loop:
    movupd (%rsi), %xmm0    # load 2 doubles (unaligned)
    mulpd %xmm1, %xmm0      # multiply
    movupd %xmm0, (%rsi)    # store back
    add $16, %rsi           # advance by 2 doubles
    dec %rcx
    jnz .Lpair_loop

    # If n was even, we are done
    test $1, %rdi
    jz  .Ldone

    # If odd, process the last element (which is now at %rsi because we advanced)
    # Note: if n was odd, after the pair loop we have one element left.
    # Actually, we computed pairs = n/2, and if odd, one element remains. The pointer after loop points to that element.
    # So just do scalar multiply on the last element.
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0      # note %xmm1 still has a in low lane (also high but ok)
    movsd %xmm0, (%rsi)
    jmp .Ldone

.Lscalar_loop:
    # Simple scalar loop for n < 2 or fallback
    test %rdi, %rdi
    jle .Ldone              # n >=1 per spec, but safe
.Lscalar:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0      # careful: we must multiply by a, not by itself.
    # Oops, we overwrote xmm0 with loaded value. We need a still. Let's fix:
    # Actually, we should keep a in a separate register.
    # Let's redo properly.
    # For scalar loop, we'll use xmm1 as a copy.
    # We'll allocate a separate register for a.
    # Since we already used xmm1 for a copy, but we may explore.

    # For simplicity, we'll just do a scalar loop using a kept in xmm1 (broadcast).
    # But we need to ensure xmm1 is set. We set it at start? We only set it in pair path.
    # So we need to set it in scalar path too.
    # Let's restructure: always set xmm1 = a duplicated, then use that for both scalar and vector.
    # Let's do:

    # At function entry, we have a in xmm0. We'll move to xmm1 and duplicate.
    # This is done before any branch.

    # Rewriting:
    # (This is a fresh start, no more thinking above)
    # We'll produce clean code.

    # Actually, I'll write the clean version below.

    # The above is messy; I'll rewrite clean now.

# Clean implementation:

    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    # We will use SSE2 for simplicity: process 2 at a time.
    # Step 1: broadcast a to both lanes of xmm1
    movddup %xmm0, %xmm1    # SSE3, but acceptable. If we want pure SSE2, use: movlhps %xmm0,%xmm0; shufpd $0,%xmm0,%xmm0 but simpler to use ddup.

    # Check if n >= 2
    cmp $2, %rdi
    jl  .Lscalar

    # Number of pairs
    mov %rdi, %rcx
    shr $1, %rcx            # pairs = n/2

.Lpair:
    movupd (%rsi), %xmm0    # load 2 doubles
    mulpd %xmm1, %xmm0
    movupd %xmm0, (%rsi)
    add $16, %rsi
    dec %rcx
    jnz .Lpair

    # If n even, done
    test $1, %rdi
    jz .Ldone

    # Odd: handle last element
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    ret

.Lscalar:
    # n = 1 (spec n>=1)
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
.Ldone:
    ret
.size scal, .-scal

# Wait, this code has a bug: in scalar loop, we used xmm1 as broadcast a, but we set it before the branch.
# Yes we set xmm1 = ddup(a). That's fine.

# But there's a subtlety: xmm1 is used for both lanes, and mulsd uses only low lane of xmm1, which is a. Fine.

# Also, we used movddup which is SSE3, but requirement says "may use SSE2, AVX, AVX2" – SSE3 is okay? It says "SSE2, AVX and AVX2", so SSE3 is allowed? It doesn't explicitly forbid, but to be safe, we can avoid movddup and use punpcklqdq or shufpd.

# Let's replace with pure SSE2:
# movlhps %xmm0, %xmm0 ; movapd %xmm0, %xmm1 ; shufpd $0, %xmm0, %xmm1? Actually simpler: movapd %xmm0, %xmm1; unpcklpd %xmm0, %xmm1  (this duplicates low to high? Let's recall: unpcklpd xmm1, xmm0 results in xmm0 = [xmm1.low, xmm0.low]? Actually need to be careful. Better: movapd %xmm0, %xmm1; shufpd $0, %xmm0, %xmm1 (SSE2) will duplicate low to both? shufpd with imm 0 selects low from dest and low from src? Let's verify: shufpd imm8, src, dest: For imm=0, dest = [dest.low, src.low]? Actually it's complex. Simpler: use movddup which is SSE3, but likely acceptable. The requirement says "may use SSE2, AVX and AVX2" – it doesn't say "only", so SSE3 is not prohibited. But to be strictly within listed, we can use punpcklqdq: 

# movapd %xmm0, %xmm1
# unpcklpd %xmm0, %xmm1   ; this results in xmm1 = [xmm1.low (a), xmm0.low (a)]? Actually unpcklpd takes two registers: dest = [src1.low, src2.low]. If we do unpcklpd %xmm0, %xmm1 -> xmm1 = [xmm1.low, xmm0.low] = [a, a] because both low are a. So yes, that duplicates.

# So we can use: movapd %xmm0, %xmm1; unpcklpd %xmm0, %xmm1 (dest is %xmm1)

# I'll use that for safety.

# Also, we should handle the case n=0 just in case, but spec says n>=1. Still we can have a check.

# Final code:

    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    test %rdi, %rdi
    jle .Ldone              # if n<=0, return

    # Broadcast a to both lanes of xmm1 using SSE2
    movapd %xmm0, %xmm1
    unpcklpd %xmm0, %xmm1   # xmm1 = [a, a]

    # If n >= 2, do vector loop
    cmp $2, %rdi
    jl .Lscalar

    # Process pairs
    mov %rdi, %rcx
    shr $1, %rcx            # number of pairs

.Lpair:
    movupd (%rsi), %xmm0    # load 2 doubles
    mulpd %xmm1, %xmm0
    movupd %xmm0, (%rsi)
    add $16, %rsi
    dec %rcx
    jnz .Lpair

    # If even, done
    test $1, %rdi
    jz .Ldone

    # Odd: handle last element
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    ret

.Lscalar:
    # n == 1
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)

.Ldone:
    ret
.size scal, .-scal

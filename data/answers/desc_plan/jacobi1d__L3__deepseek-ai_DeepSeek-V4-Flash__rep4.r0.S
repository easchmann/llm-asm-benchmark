.globl jacobi1d
.text

# Constant 1/3 in double precision
.section .rodata
.align 32
const_third:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333

j acobi1d:  # note: fixed typo in label
j acobi1d:
    pushq %rbp
    movq %rsp, %rbp

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # If n <= 2, nothing to do (defensive)
    cmpq $3, %rsi
    jl .Ldone

    # Store base pointers
    movq %rdx, %r12          # r12 = A base
    movq %rcx, %r13          # r13 = B base

    # Compute vector count and remainder
    movq %rsi, %r14          # r14 = n
    subq $2, %r14            # r14 = n-2 (interior elements)
    movq %r14, %r15
    shrq $2, %r15            # r15 = (n-2) / 4  (number of AVX2 vectors)
    movq %r14, %rax
    andq $3, %rax            # rax = (n-2) % 4 (remainder)

    # Store remainder in a stack slot or keep in r14? We'll reuse r14 later.
    # Use rbp - 8 for remainder; keep it simple.
    pushq %rax               # save remainder on stack (8 bytes)
    subq $8, %rsp            # align stack again? Actually just use push/pop.

    # If vector count > 0, we must ensure no out-of-bounds read for the last vector.
    # Vector reading: for a vector starting at i, we access A[i-1], A[i], A[i+1] with offset (i-1), i, i+1.
    # The last vector starts at i = (vec_count-1)*4 + 1.  It reads up to index i+4 = (vec_count-1)*4+5.
    # We need that <= n-1 (the last valid index is n-1).
    # Condition: (vec_count-1)*4 + 5 <= n-1  ->  vec_count*4 + 1 <= n-1
    # If not, decrease vec_count by 1 and add 4 to remainder.

    movq %r15, %rax          # rax = vec_count
    imulq $4, %rax           # rax = vec_count*4
    incq %rax                # rax = vec_count*4 + 1
    cmpq %rsi, %rax          # compare with n (since n-1 is last index)
    jle .Lok_vec             # if vec_count*4+1 <= n, it's safe
    decq %r15                # otherwise vec_count--
    addq $4, (%rsp)          # remainder += 4 (we stored remainder on stack)

.Lok_vec:
    # r15 = safe vector count
    # (rsp) = remainder

    # Preload 1/3 constant into ymm15
    vbroadcastsd const_third(%rip), %ymm15

    # Outer loop over tsteps
    movq %rdi, %rbx          # rbx = tsteps
    testq %rbx, %rbx
    jle .Ldone

.Ltstep_loop:
    # ---- Pass 1: Update B[i] from A[i-1], A[i], A[i+1] ----
    # Pointer for B writing: start at B[1] => r13 + 8
    # Pointer for A reading: start at A[0] for offset -1? We'll use offset addressing.

    movq %r12, %r8           # r8 = A base
    movq %r13, %r9           # r9 = B base
    xorq %r10, %r10          # index counter (in doubles)
    movq %r15, %r11          # vector count

    # Vector loop
    testq %r11, %r11
    jz .Lvector_done1

.Lvector_loop1:
    # Load A[i-1 .. i+2] at offset (index-1)*8
    movq %r10, %rax
    decq %rax                # index-1
    shlq $3, %rax            # *8
    vmovupd (%r8,%rax), %ymm0   # ymm0 = A[i-1..i+2]

    # Load A[i .. i+3] at offset index*8
    movq %r10, %rax
    shlq $3, %rax
    vmovupd (%r8,%rax), %ymm1   # ymm1 = A[i..i+3]

    # Load A[i+1 .. i+4] at offset (index+1)*8
    movq %r10, %rax
    incq %rax
    shlq $3, %rax
    vmovupd (%r8,%rax), %ymm2   # ymm2 = A[i+1..i+4]

    # Sum
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0

    # Multiply by 1/3
    vmulpd %ymm15, %ymm0, %ymm0

    # Store to B[i .. i+3]
    movq %r10, %rax
    shlq $3, %rax
    vmovupd %ymm0, (%r9,%rax)

    # Increment index by 4
    addq $4, %r10
    decq %r11
    jnz .Lvector_loop1

.Lvector_done1:
    # Scalar remainder
    movq (%rsp), %rax        # remainder
    testq %rax, %rax
    jz .Lscalar_done1

.Lscalar_loop1:
    # i = r10 (current index)
    # Compute B[i] = (A[i-1]+A[i]+A[i+1]) / 3
    movq %r10, %rax
    leaq -1(%rax), %rcx     # i-1
    shlq $3, %rcx            # byte offset for i-1
    movsd (%r8,%rcx), %xmm0  # A[i-1]

    movq %r10, %rcx
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + A[i]

    leaq 1(%r10), %rcx
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + A[i+1]

    mulsd const_third(%rip), %xmm0

    movq %r10, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%r9,%rcx)

    incq %r10
    decq %rax
    jnz .Lscalar_loop1

.Lscalar_done1:
    # ---- Pass 2: Update A[i] from B[i-1], B[i], B[i+1] ----
    # Now read from B (r13), write to A (r12)
    movq %r13, %r8           # r8 = B base
    movq %r12, %r9           # r9 = A base
    xorq %r10, %r10
    movq %r15, %r11

    # Vector loop
    testq %r11, %r11
    jz .Lvector_done2

.Lvector_loop2:
    movq %r10, %rax
    decq %rax
    shlq $3, %rax
    vmovupd (%r8,%rax), %ymm0   # B[i-1..i+2]

    movq %r10, %rax
    shlq $3, %rax
    vmovupd (%r8,%rax), %ymm1   # B[i..i+3]

    movq %r10, %rax
    incq %rax
    shlq $3, %rax
    vmovupd (%r8,%rax), %ymm2   # B[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    movq %r10, %rax
    shlq $3, %rax
    vmovupd %ymm0, (%r9,%rax)

    addq $4, %r10
    decq %r11
    jnz .Lvector_loop2

.Lvector_done2:
    movq (%rsp), %rax
    testq %rax, %rax
    jz .Lscalar_done2

.Lscalar_loop2:
    movq %r10, %rax
    leaq -1(%rax), %rcx
    shlq $3, %rcx
    movsd (%r8,%rcx), %xmm0  # B[i-1]

    movq %r10, %rcx
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + B[i]

    leaq 1(%r10), %rcx
    shlq $3, %rcx
    addsd (%r8,%rcx), %xmm0  # + B[i+1]

    mulsd const_third(%rip), %xmm0

    movq %r10, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%r9,%rcx)

    incq %r10
    decq %rax
    jnz .Lscalar_loop2

.Lscalar_done2:
    # Next tstep
    decq %rbx
    jnz .Ltstep_loop

.Ldone:
    # Restore stack (remove remainder slot)
    addq $8, %rsp

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* 
   void jacobi1d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
*/

jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Load constants
    movapd   .Lone_third(%rip), %xmm15        # scalar 1/3 for tail
    vbroadcastsd .Lone_third(%rip), %ymm14   # vector 1/3 for AVX

    # Save original pointers
    movq    %rdx, %r14                      # r14 = A base (callee-saved)
    
    # Compute loop parameters
    movq    %rsi, %r10                      # r10 = n
    subq    $2, %r10                        # r10 = n-2 = M (number of interior elements)
    movq    %r10, %rbx                      # rbx = M (callee-saved)
    shrq    $2, %rbx                        # rbx = M / 4 = vec_count
    movq    %rbx, %r11                      # r11 = vec_count
    imulq   $4, %r11, %r11                  # r11 = 4*vec_count (elements processed by vector loop)
    movq    %r10, %r12                      # r12 = M
    subq    %r11, %r12                      # r12 = M - 4*vec_count = tail_count (callee-saved)

    # Prepare pointers for vector loop starting at index 1 (byte offset 8)
    leaq    8(%rdx), %r9                    # r9 = A + 8  (points to A[1])
    leaq    8(%rcx), %r8                    # r8 = B + 8  (points to B[1])

    # Save original B pointer (callee-saved)
    movq    %rcx, %r13                      # r13 = B base

    # Outer loop counter
    movq    %rdi, %r10                      # r10 = tsteps (caller-saved, but we save it to stack)

    # If there are no full vectors, skip straight to scalar
    testq   %rbx, %rbx
    jz      .Lscalar_setup

.Ltstep_loop:
    # ---- Step 1: B[1..] = (A[i-1]+A[i]+A[i+1])/3 ----
    movq    %r9, %r11                       # r11 = A pointer for reading
    movq    %r8, %r12                       # r12 = B pointer for writing
    movq    %rbx, %rcx                      # rcx = vec_count

.Lvec_b_step:
    vmovupd -8(%r11), %ymm0                # A[i-1 .. i+2]
    vmovupd (%r11), %ymm1                  # A[i   .. i+3]
    vmovupd 8(%r11), %ymm2                 # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm3            # sum = v0 + v1
    vaddpd  %ymm2, %ymm3, %ymm3            # sum += v2
    vmulpd  %ymm14, %ymm3, %ymm3           # sum * (1/3)
    vmovupd %ymm3, (%r12)                  # store to B[i..i+3]

    addq    $32, %r11
    addq    $32, %r12
    decq    %rcx
    jnz     .Lvec_b_step

    # ---- Step 2: A[1..] = (B[i-1]+B[i]+B[i+1])/3 ----
    movq    %r8, %r11                       # r11 = B pointer for reading
    movq    %r9, %r12                       # r12 = A pointer for writing
    movq    %rbx, %rcx                      # rcx = vec_count

.Lvec_a_step:
    vmovupd -8(%r11), %ymm0                # B[i-1 .. i+2]
    vmovupd (%r11), %ymm1                  # B[i   .. i+3]
    vmovupd 8(%r11), %ymm2                 # B[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%r12)                  # store to A[i..i+3]

    addq    $32, %r11
    addq    $32, %r12
    decq    %rcx
    jnz     .Lvec_a_step

    decq    %r10
    jnz     .Ltstep_loop

    # After vector loops, handle remainder
    movq    %r12, %r11                     # r11 = tail_count
    testq   %r11, %r11
    jz      .Ldone

    # Setup scalar tail - compute pointers for tail start
    movq    %rbx, %r11                     # vec_count
    imulq   $4, %r11, %r11                  # 4*vec_count
    leaq    (%r9,%r11,8), %r11             # A + 8 + 32*vec_count -> A[1+4*vec_count]
    movq    %r11, %r12                     # A pointer for tail (callee-saved)
    movq    %r8, %r11                       # B+8
    addq    %r11, %r11                      # wrong, let me fix this properly
    movq    %r8, %r11                       # B+8
    addq    %r11, %r11                      # this is wrong
    
    ; Actually let me redo this part properly
    movq    %r8, %r11                       # B+8
    addq    $32, %r11                       # B+8+32  -> this is only 1 element, wrong
    
; OK let me recalculate cleanup properly
    movq    %rbx, %r11                      # vec_count
    shlq    $2, %r11                        # 4*vec_count
    shlq    $3, %r11                        # 32*vec_count = bytes offset
    leaq    (%r9,%r11), %r12               # A + 8 + 32*vec_count = A[1+4*vec_count]
    leaq    (%r8,%r11), %r13               # B + 8 + 32*vec_count = B[1+4*vec_count]
    movq    %r12, %r11                     # A pointer for scalar
    movq    %r13, %r12                     # B pointer (need to save properly)
    movq    %r11, %r12                     # B pointer
    movq    %r11, %r12                     # B pointer
    # OK I'm overcomplicating this. Let me do it clean.

    # Compute tail pointers from scratch each outer iteration
    # r9 = A+8, r8 = B+8
    movq    %rbx, %r11                      # vec_count
    shlq    $2, %r11                        # 4*vec_count
    shlq    $3, %r11                        # 32*vec_count (bytes)
    leaq    (%r9,%r11), %r12               # A_tail = A+8+32*vec_count = A[1+4*vec_count]
    leaq    (%r8,%r11), %r13               # B_tail = B+8+32*vec_count = B[1+4*vec_count]
    
    # Reset outer loop counter
    movq    %r10, %r11                      # save current tsteps? No, we already used r10.
    # Actually r10 was decremented in the vector loop, so save original tsteps
    # Let me fix by saving tsteps to stack at prologue
    # But we can just compute it: tsteps was in rdi at entry
    # Save it on stack during prologue
    movq    %rdi, -8(%rsp)                  # save tsteps (already pushed 4 regs, so -8 is safe)

.Lscalar_tstep_loop:
    # Step 1 scalar
    movq    %r12, %r11                     # A pointer for reading
    movq    %r13, %rcx                     # B pointer for writing
    movq    %r10, %r14                     # tail_count (need to reload from stack or recompute)
    # Hmm, I lost tail_count. Let me reload it from stack.

    # Actually this is getting messy. Let me just redo the whole scalar part cleanly.
    # I'll save tail_count on stack too.

    # ...
    
    # OK, let me just write this cleanly from scratch.
    # The issue is primarily that I lost track of registers. Let me write a clean version.

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save original arguments
    movq    %rdi, %r15                      # r15 = tsteps (callee-saved)
    movq    %rsi, %r14                      # r14 = n (callee-saved)
    movq    %rdx, %r13                      # r13 = A base (callee-saved)
    movq    %rcx, %r12                      # r12 = B base (callee-saved)

    # Load constants
    movapd   .Lone_third(%rip), %xmm15        # scalar 1/3 for tail
    vbroadcastsd .Lone_third(%rip), %ymm14   # vector 1/3 for AVX

    # Compute vector count and tail count
    movq    %r14, %rax                      # n
    subq    $2, %rax                        # n-2 = M
    movq    %rax, %rbx                      # rbx = M
    shrq    $2, %rbx                        # rbx = M/4 = vec_count
    movq    %rbx, %r11                      # r11 = vec_count
    imulq   $4, %r11, %r11                  # r11 = 4*vec_count (bytes offset = 32*vec_count)
    movq    %rax, %r10                      # r10 = M
    subq    %r11, %r10                      # r10 = tail_count

    # Prepare pointers for vector loop starting at index 1
    leaq    8(%r13), %r8                    # r8 = A+8  (A[1])
    leaq    8(%r12), %r9                    # r9 = B+8  (B[1])

    # If no full vectors, go to scalar-only
    testq   %rbx, %rbx
    jz      .Lscalar_only

    # Main outer loop
.Louter_loop:
    movq    %r15, %r11                      # r11 = tsteps (outer loop counter)
    
.Ltstep_loop:
    # Step 1: B[1..] = (A[i-1]+A[i]+A[i+1])/3
    movq    %r8, %rax                       # A pointer for reading
    movq    %r9, %rcx                       # B pointer for writing
    movq    %rbx, %rdx                      # vec_count

.Lvec_b_step:
    vmovupd -8(%rax), %ymm0                # A[i-1..i+2]
    vmovupd (%rax), %ymm1                  # A[i..i+3]
    vmovupd 8(%rax), %ymm2                 # A[i+1..i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)                  # store to B[i..i+3]

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lvec_b_step

    # Step 2: A[1..] = (B[i-1]+B[i]+B[i+1])/3
    movq    %r9, %rax                       # B pointer for reading
    movq    %r8, %rcx                       # A pointer for writing
    movq    %rbx, %rdx                      # vec_count

.Lvec_a_step:
    vmovupd -8(%rax), %ymm0                # B[i-1..i+2]
    vmovupd (%rax), %ymm1                  # B[i..i+3]
    vmovupd 8(%rax), %ymm2                 # B[i+1..i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)                  # store to A[i..i+3]

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lvec_a_step

    decq    %r11
    jnz     .Ltstep_loop

    # Now handle scalar tail
    testq   %r10, %r10
    jz      .Ldone

    # Compute tail start pointers
    movq    %rbx, %rax                      # vec_count
    imulq   $32, %rax, %rax                # 32*vec_count (bytes offset)
    leaq    (%r8,%rax), %rsi               # A_tail = A+8+32*vec_count = A[1+4*vec_count]
    leaq    (%r9,%rax), %rdi               # B_tail = B+8+32*vec_count = B[1+4*vec_count]

    movq    %r15, %r11                      # tsteps
.Lscalar_tstep_loop:
    # Step 1 scalar
    movq    %rsi, %rax                     # A pointer
    movq    %rdi, %rcx                     # B pointer
    movq    %r10, %rdx                     # tail_count

.Lscalar_b_step:
    movsd   -8(%rax), %xmm0                # A[i-1]
    addsd   (%rax), %xmm0                  # + A[i]
    addsd   8(%rax), %xmm0                 # + A[i+1]
    mulsd   %xmm15, %xmm0                  # * (1/3)
    movsd   %xmm0, (%rcx)                  # B[i]
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lscalar_b_step

    # Step 2 scalar
    movq    %rsi, %rcx                     # A pointer (write)
    movq    %rdi, %rax                     # B pointer (read)
    movq    %r10, %rdx                     # tail_count

.Lscalar_a_step:
    movsd   -8(%rax), %xmm0                # B[i-1]
    addsd   (%rax), %xmm0                  # + B[i]
    addsd   8(%rax), %xmm0                 # + B[i+1]
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rcx)                  # A[i]
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lscalar_a_step

    decq    %r11
    jnz     .Lscalar_tstep_loop

    jmp     .Ldone

    # Scalar-only path (no full vectors)
.Lscalar_only:
    movq    %r14, %r10                     # n
    subq    $2, %r10                       # n-2 = M (interior count)
    movq    %r15, %r11                     # tsteps
    leaq    8(%r13), %rsi                  # A+8
    leaq    8(%r12), %rdi                  # B+8

.Lscalar_only_outer:
    # Step 1
    movq    %rsi, %rax                     # A pointer
    movq    %rdi, %rcx                     # B pointer
    movq    %r10, %rdx                     # count

.Lscalar_only_b:
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lscalar_only_b

    # Step 2
    movq    %rsi, %rcx                     # A pointer (write)
    movq    %rdi, %rax                     # B pointer (read)
    movq    %r10, %rdx                     # count

.Lscalar_only_a:
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lscalar_only_a

    decq    %r11
    jnz     .Lscalar_only_outer
    jmp     .Ldone

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333

    .section .note.GNU-stack,"",@progbits

    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    // rdi = tsteps, rsi = n, rdx = A, rcx = B
    
    // tsteps must be >= 1; loop counter
    // rsi = n >= 3
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save arguments in callee-saved registers
    movq %rdi, %r15      // r15 = tsteps
    movq %rsi, %r14      // r14 = n
    movq %rdx, %r12      // r12 = A pointer
    movq %rcx, %r13      // r13 = B pointer

    // Row stride in bytes = n * 8
    movq %r14, %rbx
    shlq $3, %rbx        // rbx = stride = n*8

    // bt = tsteps
    testq %r15, %r15
    jle .Ldone
    cmpq $3, %r14
    jl .Ldone           // n < 3 -> nothing to do

.Ltstep_loop:
    // ----- Pass 1: update B from A -----
    // src_start = &A[0][0]  + stride = &A[1][0]
    // dst_start = &B[1][0]  (row i=1)
    // r15 = tsteps -> we can use it as outer counter.
    // Row counter = n-2
    movq %r14, %rcx
    subq $2, %rcx        // rcx = interior rows = n-2

    // src_ptr = r12 (A base)
    // dst_ptr = r13 (B base)
    
    // Pointer stubs:
    // A[i-1] = A + i*stride
    // A[i]   = A + i*stride + stride
    // A[i+1] = A + i*stride + 2*stride
    // B[i]   = B + i*stride + stride

    leaq (%r12), %r8     // r8 = &A row (i-1) start
    addq %rbx, %r8       // We'll set before loop: A[1*stride] ?
    // Actually, let's compute pointed to row data first.

    // Compute base address of row pointers
    leaq (%r12, %rbx), %r8  // A row 1 base? No wait, row 0 is r12.
    // Row 0 base = r12
    // Row 1 base = r12 + stride
    // Row 2 base = r12 + 2*stride
    // dst Row 1 = r13 + stride

    leaq (%r12), %r8               // row 0 (for first iteration of i=1)
    leaq (%r12, %rbx, 1), %r9      // row 1
    leaq (%r12, %rbx, 2), %r10     // row 2
    leaq (%r13, %rbx, 1), %r11     // dst row 1

    // Set up column count
    movq %r14, %rax
    subq $2, %rax                  // interior cols = n-2

    // Load constant 0.2 into ymm
    vbroadcastsd .zero_pt_two(%rip), %ymm7

    // Row loop loop count rcx
.Lrow_loop_pass1:
    pushq %rcx              // push row counter
    movq %rax, %rcx         // rcx = interior_cols counter

    // Advance interior pointers to col 1
    leaq 8(%r8), %rdx       // top
    leaq 8(%r9), %rdi       // mid
    leaq 8(%r10), %rsi      // bot
    leaq 8(%r11), %rbp      // dest (use rbp override? no rbp is frame). Use another reg.
    // We need another reg for dest. Push rbp? No. Just use rdx(src_top), rdi(src_mid), rsi(src_bot).
    // Where dest? Let's pick r11 base and increment when needed.
    
    // Redefine:
    // During col loop:
    // in_srctop  -> rdx
    // in_srcmid  -> rdi
    // in_srcbot  -> rsi
    // out_dst    -> rcx (But rcx is originally interior_cols counter)
    
    // We pushed row_counter rcx. The local counter for cols can be stored in rbx?? No, rbx is stride.
    
    // We need better register allocation!
    // Pushes happen in the outer call, so many regs are free.
    // rbx = stride (must preserve across rows)
    // r12 = A original base (must preserve)
    // r13 = B original base (must preserve)
    // r8 = src_row[i-1]
    // r9 = src_row[i]
    // r10 = src_row[i+1]
    // r11 = dst_row[i]
    // rax = cols counter
    // rcx = row counter (pushed)
    // rdx, rdi, rsi, rbp can be used as locals.

    // Let's use rdx for col counter!
    movq %rax, %rdx        // rdx = cols counter (copy of rax)

    // Pointers must advance.
    // We'll compute per-entry addresses relative to r8, r9, r10, r11.
    // Increment r8, r9, r10, r11 by 8 at start (skip col 0)
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11

    // Vector loop check
    cmpq $4, %rdx
    jb .Lscalar_loop_start_pass1
    
.Lvector_loop_pass1:
    vmovupd (%r9), %ymm0         // center A[i][j]
    vaddpd (%r8), %ymm0, %ymm0   // + top A[i-1][j]
    vaddpd (%r10), %ymm0, %ymm0  // + bot A[i+1][j]

    vmovupd -8(%r9), %ymm1       // left  A[i][j-1]
    vaddpd 8(%r9), %ymm1, %ymm1  // + right A[i][j+1]

    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0

    vmovupd %ymm0, (%r11)

    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11

    subq $4, %rdx
    cmpq $4, %rdx
    jae .Lvector_loop_pass1

.Lscalar_loop_start_pass1:
    testq %rdx, %rdx
    jz .Lcol_done_pass1
    
.Lscalar_loop_pass1:
    movsd (%r9), %xmm0
    addsd (%r8), %xmm0
    addsd (%r10), %xmm0
    addsd -8(%r9), %xmm0
    addsd 8(%r9), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r11)

    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11

    subq $1, %rdx
    jnz .Lscalar_loop_pass1

.Lcol_done_pass1:
    // Move row base pointers down by stride
    addq %rbx, %r8
    addq %rbx, %r9
    addq %rbx, %r10
    addq %rbx, %r11

    popq %rcx              // restore row counter
    subq $1, %rcx
    jnz .Lrow_loop_pass1

    // Swap A and B pointers for next pass
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13

    // ----- Pass 2: update B(new) from A(new) which physically means A_old written to B_new -----
    // Actually we already swapped r12, r13. r12 now points to original B. r13 points to original A.
    // Because pass2 does: Write to A (which was called destination) from B (which was source).
    // In memory: A_new = update(B_old_after_pass1).
    // Since after pass1 B has been updated, we can use current A (r12 = orig A) as source and write to B (r13 = orig B)? Wait.
    
    // Let's simply use exact same loop structure again.
    // Note: in pass 2, "dest" must be original A array and "src" must be original B array.
    // We swapped r12 <-> r13. So now r12 = orig B. r13 = orig A.
    // Ah, actually it doesn't matter physically, because both arrays run jacobi updates independently alternately.
    
    // Using same code block refactored into a function would be cleaner, but we'll duplicate the loop logic.
    
    movq %r14, %rcx
    subq $2, %rcx

    leaq (%r12), %r8
    leaq (%r12, %rbx, 1), %r9
    leaq (%r12, %rbx, 2), %r10
    leaq (%r13, %rbx, 1), %r11

    movq %r14, %rax
    subq $2, %rax
    vbroadcastsd .zero_pt_two(%rip), %ymm7

.Lrow_loop_pass2:
    pushq %rcx
    movq %rax, %rdx

    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11

    cmpq $4, %rdx
    jb .Lscalar_loop_start_pass2

.Lvector_loop_pass2:
    vmovupd (%r9), %ymm0
    vaddpd (%r8), %ymm0, %ymm0
    vaddpd (%r10), %ymm0, %ymm0

    vmovupd -8(%r9), %ymm1
    vaddpd 8(%r9), %ymm1, %ymm1

    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm7, %ymm0, %ymm0

    vmovupd %ymm0, (%r11)

    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11

    subq $4, %rdx
    cmpq $4, %rdx
    jae .Lvector_loop_pass2

.Lscalar_loop_start_pass2:
    testq %rdx, %rdx
    jz .Lcol_done_pass2

.Lscalar_loop_pass2:
    movsd (%r9), %xmm0
    addsd (%r8), %xmm0
    addsd (%r10), %xmm0
    addsd -8(%r9), %xmm0
    addsd 8(%r9), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r11)

    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11

    subq $1, %rdx
    jnz .Lscalar_loop_pass2

.Lcol_done_pass2:
    addq %rbx, %r8
    addq %rbx, %r9
    addq %rbx, %r10
    addq %rbx, %r11

    popq %rcx
    subq $1, %rcx
    jnz .Lrow_loop_pass2

    // Swap back: r12 <-> r13
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13

    // Decrement tsteps
    subq $1, %r15
    jnz .Ltstep_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .align 8
.zero_pt_two:
    .double 0.2

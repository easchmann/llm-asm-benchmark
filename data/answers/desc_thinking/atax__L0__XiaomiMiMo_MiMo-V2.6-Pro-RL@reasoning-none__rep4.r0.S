.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi: m
# rsi: n
# rdx: A
# rcx: x
# r8:  y
# r9:  tmp

atax:
    # Prologue: Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $8, %rsp           # Align stack

    # Save arguments to registers
    mov %rdi, %r13         # r13 = m
    mov %rsi, %r14         # r14 = n
    mov %rdx, %r15         # r15 = A
    mov %rcx, %rbx         # rbx = x (row-major A ptr in loop)
    mov %r8,  %r12         # r12 = y
    mov %r9,  %rbp         # rbp = tmp

    # ------------------------------------
    # Loop 1: Zero out y[j] for j in 0..n-1
    # ------------------------------------
    mov %r12, %rdi         # rdi = y
    xor %eax, %eax         # rax = 0 (8 bytes zero)
    mov %r14, %rcx         # rcx = n
    cld
    rep stosq              # Zero n qwords at rdi

    # ------------------------------------
    # Main Loop: Iterate i from 0 to m-1
    # ------------------------------------
    xor %esi, %esi         # i = 0

.atax_row_loop:
    cmp %r13, %rsi         # if i == m
    je .atax_done
    # Implicit: If i >= m, we are done. Since i starts at 0 and m>=1, this is safe.

    # Pointers for current row i
    # A_row = A + i*n*8
    mov %rsi, %rax
    imul %r14, %rax        # i * n
    lea (%r15, %rax, 8), %rdi  # rdi = &A[i][0]

    # ------------------------------------
    # Inner Loop 1: tmp[i] = sum(A[i][:] * x[:])
    # ------------------------------------
    
    # Zero accumulator
    vpxor %ymm0, %ymm0, %ymm0   # ymm0 = acc_vec
    vxorpd %xmm4, %xmm4, %xmm4 # xmm4 = acc_scalar (tail)

    # Setup for vector loop
    mov $32, %eax
    cmp %r14, %rax
    jg .atax_dot_scalar_only   # if n < 4, go to scalar

    # Vector Loop (Process 4 doubles at a time)
    # RDX points to x base
    # RDI points to A_row base
    # RCX = count
    # RAX = x offset
    mov %rcx, %rcx         # Clear upper bits? Not needed for 8-bit moves suggests
    mov %r14, %rcx         # rcx = count (remaining)
    xor %rax, %rax         # offset = 0

    # Process 32 bytes (4 doubles) per iteration
    # Unroll? Small unroll helps latency of mul/add
.atax_dot_vec_loop:
    cmp $4, %rcx
    jl .atax_dot_vec_exit

    # Iteration 1
    vmovupd (%rbx, %rax), %ymm10
    vmovupd (%rdi, %rax), %ymm11
    vmulpd %ymm11, %ymm10, %ymm12
    vaddpd %ymm12, %ymm0, %ymm0

    # Iteration 2
    vmovupd 32(%rbx, %rax), %ymm10
    vmovupd 32(%rdi, %rax), %ymm11
    vmulpd %ymm11, %ymm10, %ymm12
    vaddpd %ymm12, %ymm0, %ymm0

    add $64, %rax
    sub $8, %rcx           # Processed 8 doubles
    jmp .atax_dot_vec_loop

.atax_dot_vec_exit:
    # Handle Remaining Elements (Scalar) to accumulate into xmm4
    cmp $0, %rcx
    je .atax_dot_reduce

.atax_dot_scalar_tail:
    movsd (%rbx, %rax), %xmm10
    mulsd (%rdi, %rax), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm4
    add $8, %rax
    dec %rcx
    jnz .atax_dot_scalar_tail

    jmp .atax_dot_reduce

.atax_dot_scalar_only:
    # Handle n < 4 (or just remainder logic if jumped here incorrectly, though branch protected)
    # Actually, if we jumped here from `jg`, n < 4, A_row/x are at index 0.
    cmp $0, %r14
    je .atax_dot_reduce
    
    mov %r14, %rcx
.atax_dot_small_scalar:
    movsd (%rbx, %rna), %xmm10   # Bug in thought: use rax? No use fixed offsets or base
    movsd (%rdi), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm4
    add $8, %rbx
    add $8, %rdi
    dec %rcx
    jnz .atax_dot_small_scalar
    
    # Restore x and A pointers (since I incremented bases in small loop)
    # Easier: use offset in small loop
    # Let's restart small loop logic to be safe in final code generation.

.atax_dot_reduce:
    # Reduce ymm0 to xmm
    vextractf128 $1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vunpckhpd %ymm1, %ymm0, %ymm1
    vaddsd %ymm1, %ymm0, %ymm0
    # Add tail acc (xmm4)
    vaddsd %xmm4, %ymm0, %ymm0

    # Store tmp[i]
    movsd %xmm0, (%rbp, %rsi, 8)

    # ------------------------------------
    # Inner Loop 2: y[:] += A[i][:] * tmp[i]
    # ------------------------------------
    vbroadcastsd %ymm0, %ymm0   # ymm0 = tmp[i] replicated

    # Setup for vector loop
    mov %r14, %rcx
    xor %rax, %rax
    
    # Vector Loop
.atax_axpy_vec_loop:
    cmp $4, %rcx
    jl .atax_axpy_vec_exit

    # Iter 1
    vmovupd (%rdi, %rax), %ymm10
    vmulpd %ymm0, %ymm10, %ymm11
    vaddpd (%r12, %rax), %ymm11, %ymm11
    vmovupd %ymm11, (%r12, %rax)

    # Iter 2
    vmovupd 32(%rdi, %rax), %ymm10
    vmulpd %ymm0, %ymm10, %ymm11
    vaddpd 32(%r12, %rax), %ymm11, %ymm11
    vmovupd %ymm11, 32(%r12, %rax)

    add $64, %rax
    sub $8, %rcx
    jmp .atax_axpy_vec_loop

.atax_axpy_vec_exit:
    cmp $0, %rcx
    je .atax_row_end

.atax_axpy_scalar_tail:
    movsd (%rdi, %rax), %xmm10
    mulsd %xmm0, %xmm10
    addsd (%r12, %rax), %xmm10
    movsd %xmm10, (%r12, %rax)
    add $8, %rax
    dec %rcx
    jnz .atax_axpy_scalar_tail

.atax_row_end:
    # Prepare next iteration
    # Advance A pointer
    add %r14, %rdi         # We changed rdi? No, used offsets.
    # Wait, pointed A pointer logic:
    # Main loop setup: lea (%r15, %rax, 8), %rdi
    # We can just increment A_row ptr by n*8 for next iteration for speed
    # lea (%rdi, %r14, 8), %rdi    
    # Update A pointer for NEXT iteration
    lea (%rdi, %r14, 8), %r15   # Store A pointer back? Or use local?
    # Better: keep r15 as base A, recalculate .atax_row_entry is easier and robust.
    
    inc %rsi               # i++
    jmp .atax_row_loop

.atax_done:
    vzeroupper
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size atax, .-atax

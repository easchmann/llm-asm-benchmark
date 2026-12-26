.section .rodata
.align 32
c_0_125: .double 0.125
c_0_25:  .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # Stack space for n_minus_2

    # Arguments: RDI = tsteps, RSI = n, RDX = A, RCX = B
    mov %rsi, %r14          # R14 = n
    mov %rdx, %r8           # R8 = global_src (A)
    mov %rcx, %r9           # R9 = global_dst (B)
    shl $1, %rdi            # RDI = 2 * tsteps (total sub-steps)

    # Compute strides
    mov %r14, %r13
    shl $3, %r13            # R13 = j_stride = n * 8
    mov %r14, %r12
    imul %r13, %r12         # R12 = i_stride = n * n * 8

    # Compute n_minus_2 = n - 2
    mov %r14, %rax
    sub $2, %rax
    mov %rax, (%rsp)        # Save n_minus_2

    # Compute vc = (n-2) / 4 (number of vector iterations)
    mov %rax, %r15
    shr $2, %r15            # R15 = vc

    # Broadcast constants
    vbroadcastsd c_0_125(%rip), %ymm14
    vbroadcastsd c_0_25(%rip),  %ymm15

    # Main loop over sub-steps
.Lsub_step_loop:
    # i loop: 1 <= i <= n-2
    mov $1, %rbx            # i = 1
    mov %r8, %r10           # R10 = global_src (preserve)
    mov %r9, %r11           # R11 = global_dst (preserve)
.Li_loop:
    # Precompute plane base pointers for this i
    mov %rbx, %rax
    imul %r12, %rax         # i * i_stride
    add %r10, %rax          # plane_src = global_src + i*i_stride
    mov %rax, %rbp          # Save plane_src in RBP

    mov %rbx, %rax
    imul %r12, %rax
    add %r11, %rax          # plane_dst = global_dst + i*i_stride
    mov %rax, %rsi          # Save plane_dst in RSI

    lea (%rbp, %r12), %rdx  # plane_ip1 = plane_src + i_stride
    lea (%rbp, -%r12), %rcx # plane_im1 = plane_src - i_stride

    # j loop: 1 <= j <= n-2
    mov $1, %rax            # j = 1
    mov %r13, %rdi          # RDI = j_stride
    add %rbp, %rdi          # row_src = plane_src + j_stride
    add %rsi, %r13          # row_dst = plane_dst + j_stride (R13 reused)
    mov %r13, %r8           # Save row_dst in R8
    add %rdx, %r13          # row_ip1 = plane_ip1 + j_stride (R13 reused)
    mov %r13, %r9           # Save row_ip1 in R9
    add %rcx, %r13          # row_im1 = plane_im1 + j_stride (R13 reused)
    mov %r13, %r10          # Save row_im1 in R10
    lea (%rbp, %r13, 2), %r11 # row_jp1 = plane_src + 2*j_stride (R13=j_stride)
    mov %rbp, %r12          # row_jm1 = plane_src (R12 reused)

    # Restore j_stride to R13
    mov 8(%rsp), %r13       # Reload j_stride from stack? Wait, we didn't save it. 
    # Actually we need to save j_stride. Let's use stack slot.
    # We have 8 bytes at (%rsp) for n_minus_2. We can use 8(%rsp) for j_stride.
    # But we didn't allocate extra space. Let's save j_stride in R13 and restore later.
    # Better: save j_stride in R14? R14 is n. We can use R14 for n and keep j_stride in R13.
    # We overwrote R13 with row_dst calculation. Let's fix register allocation.

    # Let's restart register allocation more carefully.
    # We have callee-saved: RBX, RBP, R12, R13, R14, R15
    # We'll use:
    # R12 = i_stride
    # R13 = j_stride
    # R14 = n
    # R15 = vc
    # RBX = i
    # RBP = j
    # R8 = global_src
    # R9 = global_dst
    # R10, R11, RDI, RSI, RDX, RCX, RAX for row pointers and temps

    # We need to save j_stride across j loop. Let's keep it in R13.
    # In the above, we did "add %rsi, %r13" which destroyed j_stride.
    # Instead, compute row_dst in another register.

    # Let's rewrite the function with proper register allocation.

    # Since we're in the middle, let's just provide the fully corrected version below.

    # This is getting too complex to fix incrementally. Let me provide a completely rewritten version.

    # We'll pop registers and return, then provide the full corrected code in the next block.
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d

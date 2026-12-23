.file "jacobi2d.S"
.text
.globl jacobi2d
.type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B

jacobi2d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14        # tsteps
    movq %rsi, %r15        # n
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B

    # Check if n < 3, if so return (though spec says n>=3)
    cmpq $3, %r15
    jl .Lreturn

    # Check if tsteps == 0
    testq %r14, %r14
    je .Lreturn

    # Precompute stride = n * 8 (bytes per row)
    leaq (%r15,%r15,4), %rax    # n * 5
    salq $3, %rax                # n * 40? No.
    # Correct stride: n * 8
    movq %r15, %rax
    salq $3, %rax                # %rax = n * 8 (stride in bytes)
    movq %rax, %rbp              # Save stride in rbp

    # Precompute constants
    # 0.2 in double
    movq $0x3fc999999999999a, %rax  # 0.2
    movq %rax, %r8
    vmovq %r8, %xmm8
    vbroadcastsd %xmm8, %ymm8       # ymm8 = [0.2, 0.2, 0.2, 0.2]

    # Loop over tsteps
    movq %r14, %rcx        # tsteps counter
.Ltstep_loop:
    # --- Pass 1: A -> B ---
    # Pointers: src = A (%r12), dst = B (%r13)
    movq %r12, %rsi        # src base
    movq %r13, %rdi        # dst base
    call .Lkernel          # Result in B

    # --- Pass 2: B -> A ---
    # Pointers: src = B (%r13), dst = A (%r12)
    movq %r13, %rsi        # src base
    movq %r12, %rdi        # dst base
    call .Lkernel          # Result in A

    decq %rcx
    jne .Ltstep_loop

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Kernel: computes one Jacobi step
# Arguments:
#   %rsi = src matrix base (read-only)
#   %rdi = dst matrix base (write-only)
#   %rbp = stride (n * 8)
#   %r15 = n
#   %ymm8 = 0.2
# Clobbers: rax, rbx, rcx, rdx, r8, r9, r10, r11, ymm0-ymm7
# Returns: nothing
.Lkernel:
    pushq %rbp             # Save stride (already in rbp, but we use rbp as frame base? No, rbp is stride here. We must save caller's rbp if we use it as frame pointer. But we are in a leaf function called from jacobi2d which uses rbp as stride. We must not use rbp as frame pointer here. We'll use rsp relative.)
    # Actually, jacobi2d uses rbp as stride. We are calling .Lkernel from jacobi2d. We must preserve rbp across the call? No, jacobi2d doesn't need rbp after call. But .Lkernel is internal. We can just use registers.
    # However, .Lkernel is called via CALL, so we need to preserve RBX, R12-R15, RBP.
    # But jacobi2d doesn't use RBX, R12-R15 after setting them up. It uses R14 (tsteps), R15 (n), R12 (A), R13 (B), RBP (stride).
    # We must save RBP if we modify it. We won't modify RBP.
    # We must save RBX, R12-R15 if we use them. We will use RBX, R12, R13, R14, R15.
    # So save them.
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # rbp is stride, preserved by callee? In System V, rbp is callee-saved. We must preserve it. We are not modifying it, so ok.

    # Register assignment in kernel:
    # rsi = src base
    # rdi = dst base
    # rbp = stride (bytes per row)
    # r15 = n
    # ymm8 = 0.2

    # We'll iterate i from 1 to n-2
    # For each row, iterate j from 1 to n-2 in steps of 4 (AVX2, 4 doubles per ymm)
    movq $1, %rbx          # i = 1
.Lrow_loop:
    cmpq %r15, %rbx
    jge .Lkernel_done      # if i >= n, done (actually i <= n-2)
    # Check i <= n-2
    leaq -2(%r15), %rax
    cmpq %rax, %rbx
    jg .Lkernel_done

    # Compute base pointers for row i-1, i, i+1
    # src_row_im1 = src + (i-1)*stride
    # src_row_i   = src + i*stride
    # src_row_ip1 = src + (i+1)*stride
    # dst_row_i   = dst + i*stride + 8 (since j starts at 1)

    movq %rsi, %rax
    leaq -1(%rbx), %rcx
    imulq %rbp, %rcx       # (i-1)*stride
    addq %rcx, %rax        # src_row_im1
    movq %rax, %r12        # save src_row_im1

    movq %rsi, %rax
    movq %rbx, %rcx
    imulq %rbp, %rcx       # i*stride
    addq %rcx, %rax        # src_row_i
    movq %rax, %r13        # save src_row_i

    movq %rsi, %rax
    leaq 1(%rbx), %rcx
    imulq %rbp, %rcx       # (i+1)*stride
    addq %rcx, %rax        # src_row_ip1
    movq %rax, %r14        # save src_row_ip1

    # dst_row_i = dst + i*stride + 8
    movq %rdi, %rax
    addq %rcx, %rax        # rcx still i*stride? No, rcx was (i+1)*stride. Recompute.
    movq %rbx, %rcx
    imulq %rbp, %rcx       # i*stride
    addq %rcx, %rax
    addq $8, %rax          # +8 for j=1
    movq %rax, %r11        # dst_ptr

    # Inner loop over j: 1 to n-2, step 4
    movq $1, %rax          # j = 1
    leaq -2(%r15), %rdx    # n-2
    # We'll loop while j <= n-2
    # Process 4 elements at a time
.Lcol_loop:
    cmpq %rdx, %rax
    jg .Lrow_next

    # Load src[i-1][j:j+3] (up)
    vmovupd (%r12,%rax,8), %ymm0
    # Load src[i+1][j:j+3] (down)
    vmovupd (%r14,%rax,8), %ymm1
    # Load src[i][j-1:j+2] (left) - unaligned
    vmovupd -8(%r13,%rax,8), %ymm2
    # Load src[i][j+1:j+4] (right) - unaligned
    vmovupd 8(%r13,%rax,8), %ymm3
    # Load src[i][j:j+3] (center)
    vmovupd (%r13,%rax,8), %ymm4

    # Sum: up + down
    vaddpd %ymm1, %ymm0, %ymm0
    # Add left
    vaddpd %ymm2, %ymm0, %ymm0
    # Add right
    vaddpd %ymm3, %ymm0, %ymm0
    # Add center
    vaddpd %ymm4, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd %ymm8, %ymm0, %ymm0

    # Store to dst
    vmovupd %ymm0, (%r11,%rax,8)

    addq $4, %rax
    jmp .Lcol_loop

.Lrow_next:
    incq %rbx
    jmp .Lrow_loop

.Lkernel_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits

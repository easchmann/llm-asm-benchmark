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
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14        # tsteps
    movq %rsi, %r15        # n
    movq %rdx, %r12        # A
    movq %rcx, %r13        # B

    # Precompute stride = n * 8 (bytes per row)
    movq %r15, %rbp
    salq $3, %rbp          # %rbp = stride

    # Broadcast 0.2 to YMM register
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm8   # ymm8 = [0.2, 0.2, 0.2, 0.2]

    # Outer time-step loop
    testq %r14, %r14
    je .Lreturn
.Ltstep_loop:
    # --- Pass 1: A -> B ---
    movq %r12, %rsi        # src = A
    movq %r13, %rdi        # dst = B
    call .Lkernel

    # --- Pass 2: B -> A ---
    movq %r13, %rsi        # src = B
    movq %r12, %rdi        # dst = A
    call .Lkernel

    decq %r14
    jne .Ltstep_loop

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0:
    .long 0x9999999a
    .long 0x3fc99999

.text
# Kernel: computes one Jacobi step
# Arguments:
#   %rsi = src matrix base (read-only)
#   %rdi = dst matrix base (write-only)
#   %rbp = stride (n * 8)
#   %r15 = n
#   %ymm8 = 0.2
# Clobbers: rax, rbx, rcx, rdx, r8, r9, r10, r11, ymm0-ymm7
# Callee-saved registers (rbx, r12-r15, rbp) are preserved by caller (jacobi2d)
.Lkernel:
    # We need a few more callee-saved regs for row pointers; save them.
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq $1, %rbx                # i = 1
    leaq -2(%r15), %r12          # n-2 (last interior row index)

.Lrow_loop:
    cmpq %r12, %rbx
    jg .Lkernel_done             # if i > n-2, done

    # Compute row pointers
    # src_row_im1 = src + (i-1)*stride
    leaq -1(%rbx), %rax
    imulq %rbp, %rax
    addq %rsi, %rax
    movq %rax, %r13              # src_row_im1

    # src_row_i = src + i*stride
    movq %rbx, %rax
    imulq %rbp, %rax
    addq %rsi, %rax
    movq %rax, %r14              # src_row_i

    # src_row_ip1 = src + (i+1)*stride
    leaq 1(%rbx), %rax
    imulq %rbp, %rax
    addq %rsi, %rax
    movq %rax, %r8               # src_row_ip1 (use r8, volatile)

    # dst_row_i = dst + i*stride + 8 (j=1 offset)
    movq %rbx, %rax
    imulq %rbp, %rax
    addq %rdi, %rax
    addq $8, %rax
    movq %rax, %r9               # dst_ptr (use r9, volatile)

    # Inner loop over j: 1 .. n-2, step 4
    movq $1, %rax                # j = 1
    leaq -2(%r15), %rdx          # n-2 (last interior column index)

.Lcol_loop:
    cmpq %rdx, %rax
    jg .Lrow_next                # if j > n-2, next row

    # Load 4 elements each (AVX2, 256-bit = 4 doubles)
    vmovupd (%r13,%rax,8), %ymm0      # up:    src[i-1][j..j+3]
    vmovupd (%r8,%rax,8),   %ymm1     # down:  src[i+1][j..j+3]
    vmovupd -8(%r14,%rax,8), %ymm2    # left:  src[i][j-1..j+2]
    vmovupd 8(%r14,%rax,8),  %ymm3    # right: src[i][j+1..j+4]
    vmovupd (%r14,%rax,8),   %ymm4    # center:src[i][j..j+3]

    # Sum = up + down + left + right + center
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd %ymm8, %ymm0, %ymm0

    # Store result
    vmovupd %ymm0, (%r9,%rax,8)

    addq $4, %rax                # j += 4
    jmp .Lcol_loop

.Lrow_next:
    incq %rbx                    # i += 1
    jmp .Lrow_loop

.Lkernel_done:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits

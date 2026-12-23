.section .text
# Macro for one Jacobi sweep: src in r12, dst in r13, n in rbp, stride in r14
.macro DO_SWEEP
    # Initialize row pointers for i = 1
    movq    %r12, %rax                # row_up    = src (i-1 = 0)
    leaq    (%r12,%r14), %rcx         # row_curr  = src + stride (i = 1)
    leaq    (%r12,%r14,2), %rdx       # row_down  = src + 2*stride (i+1 = 2)
    leaq    (%r13,%r14), %r8          # dst_row   = dst + stride (i = 1)

    # Loop bounds
    movq    %rbp, %r10
    subq    $2, %r10                  # i_max = n-2
    movq    %rbp, %r9
    subq    $5, %r9                   # j_vec_max = n-5 (last j that starts a full 4-element vector)

    movq    $1, %rsi                  # i = 1

1\@:  # i_loop
    movq    $1, %rdi                  # j = 1
    cmpq    $1, %r9
    jl      3\@                       # skip vector loop if n < 6

2\@:  # vec_loop (process 4 columns at a time)
    vmovupd (%rcx,%rdi,8), %ymm0      # center
    vmovupd -8(%rcx,%rdi,8), %ymm1    # left
    vmovupd 8(%rcx,%rdi,8), %ymm2     # right
    vmovupd (%rax,%rdi,8), %ymm3      # up
    vmovupd (%rdx,%rdi,8), %ymm4      # down

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0       # multiply by 0.2
    vmovupd %ymm0, (%r8,%rdi,8)       # store 4 results

    addq    $4, %rdi
    cmpq    %rdi, %r9
    jge     2\@

3\@:  # scalar_start
4\@:  # scalar_loop (process remaining 1-3 columns)
    cmpq    %rdi, %r10
    jl      5\@                       # j > n-2 ? -> next_i

    vmovsd  (%rcx,%rdi,8), %xmm0      # center
    vmovsd  -8(%rcx,%rdi,8), %xmm1    # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rcx,%rdi,8), %xmm1     # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rax,%rdi,8), %xmm1      # up
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdx,%rdi,8), %xmm1      # down
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0       # multiply by 0.2 (low 64 bits of ymm5)
    vmovsd  %xmm0, (%r8,%rdi,8)

    incq    %rdi
    jmp     4\@

5\@:  # next_i
    incq    %rsi
    addq    %r14, %rax
    addq    %r14, %rcx
    addq    %r14, %rdx
    addq    %r14, %r8
    cmpq    %rsi, %r10
    jge     1\@
.endm

.section .rodata
.align 8
CONST_0_2:
    .quad 0x3FC999999999999A   # double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers (6 × 8 = 48 bytes) + 8 bytes padding for 16-byte alignment
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              # align stack to 16 bytes (48+8=56, 8+56=64 ≡ 0 mod 16)

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # tsteps
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Compute row stride in bytes (n * 8)
    leaq    (,%rbp,8), %r14   # r14 = n * 8

    # Broadcast constant 0.2 to all four lanes of ymm5
    vbroadcastsd  CONST_0_2(%rip), %ymm5

    # Outer loop over tsteps
.Louter:
    # ----- First sweep: B <- A -----
    DO_SWEEP

    # Swap pointers so that src becomes B, dst becomes A
    movq    %r12, %rax
    movq    %r13, %r12
    movq    %rax, %r13

    # ----- Second sweep: A <- B -----
    DO_SWEEP

    # Swap back to original (A in r12, B in r13)
    movq    %r12, %rax
    movq    %r13, %r12
    movq    %rax, %r13

    decq    %rbx
    jnz     .Louter

    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d

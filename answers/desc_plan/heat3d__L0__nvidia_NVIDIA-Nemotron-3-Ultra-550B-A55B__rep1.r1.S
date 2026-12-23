.section .rodata
.align 16
.LC0:
    .quad 0x3fc0000000000000   # 0.125
.LC1:
    .quad 0x3fd0000000000000   # 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp             # 8 bytes for Row_i_end + 8 bytes padding for 16-byte alignment

    # ------------------------------------------------------------
    # Register assignment (System V AMD64 ABI):
    #   RDI = tsteps, RSI = n, RDX = A, RCX = B on entry
    #   RBX = 2*tsteps (pass counter)
    #   R12 = n
    #   R13 = n^2
    #   R14 = current source base (starts as A)
    #   R15 = current destination base (starts as B)
    #   RBP = n-5 (vector loop bound)
    #   RDI = Row_i = i*n^2 (i-loop variable)
    #   RSI = j*n (j-loop variable)
    #   RCX = j*n_end = (n-2)*n (j-loop limit)
    #   R8  = im1 row byte pointer
    #   R9  = jm1 row byte pointer
    #   R10 = center row byte pointer
    #   R11 = jp1 row byte pointer
    #   RAX = ip1 row byte pointer
    #   RDX = k (inner loop index)
    #   YMM14 = 0.125 (broadcast)
    #   YMM15 = 0.25  (broadcast)
    # ------------------------------------------------------------

    movq    %rdi, %rbx          # tsteps
    shlq    $1, %rbx            # 2*tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r14          # A (src)
    movq    %rcx, %r15          # B (dst)

    # n^2
    movq    %r12, %rax
    mulq    %r12                # RDX:RAX = n^2
    movq    %rax, %r13          # n^2

    # n-5
    movq    %r12, %rbp
    subq    $5, %rbp            # n-5

    # Row_i_end = (n-2)*n^2
    movq    %r12, %rax
    subq    $2, %rax            # n-2
    mulq    %r13                # (n-2)*n^2
    movq    %rax, (%rsp)        # store Row_i_end

    # j*n_end = (n-2)*n
    movq    %r12, %rax
    subq    $2, %rax            # n-2
    mulq    %r12                # (n-2)*n
    movq    %rax, %rcx          # RCX = j*n_end

    # Load constants 0.125 and 0.25 into YMM14, YMM15
    vmovsd  .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm14
    vmovsd  .LC1(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # Row_i = n^2 (i=1)
    movq    %r13, %rdi

.pass_loop:
    # ------------------- i-loop -------------------
.i_loop:
    movq    (%rsp), %rax        # Row_i_end
    cmpq    %rax, %rdi
    jg      .pass_done          # Row_i > Row_i_end -> pass finished

    # ------------------- j-loop -------------------
    movq    %r12, %rsi          # RSI = j*n = n (j=1)

.j_loop:
    cmpq    %rcx, %rsi          # compare j*n with j*n_end
    jg      .i_next             # j*n > j*n_end -> next i

    # Compute 5 row offsets (in elements) for current i,j
    # R10 = center = Row_i + j*n
    movq    %rdi, %r10
    addq    %rsi, %r10
    # R9 = jm1 = center - n
    movq    %r10, %r9
    subq    %r12, %r9
    # R11 = jp1 = center + n
    movq    %r10, %r11
    addq    %r12, %r11
    # R8 = im1 = (Row_i - n^2) + j*n
    movq    %rdi, %r8
    subq    %r13, %r8
    addq    %rsi, %r8
    # RAX = ip1 = (Row_i + n^2) + j*n
    movq    %rdi, %rax
    addq    %r13, %rax
    addq    %rsi, %rax

    # Convert to byte offsets for k=1: *8 + 8
    shlq    $3, %r8
    shlq    $3, %r9
    shlq    $3, %r10
    shlq    $3, %r11
    shlq    $3, %rax
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rax

    # k = 1
    movq    $1, %rdx

    # Vector loop condition: k <= n-5 ?
    cmpq    %rbp, %rdx
    jg      .scalar_loop

    # ------------------- vectorized k-loop (AVX2, 4 doubles) -------------------
.vector_loop:
    # Load 7 vectors (unaligned, 32 bytes each)
    vmovupd -8(%r14, %r10), %ymm0   # center[k-1]
    vmovupd (%r14, %r10), %ymm1     # center[k]
    vmovupd 8(%r14, %r10), %ymm2    # center[k+1]
    vmovupd (%r14, %r8), %ymm3      # im1
    vmovupd (%r14, %rax), %ymm4     # ip1
    vmovupd (%r14, %r9), %ymm5      # jm1
    vmovupd (%r14, %r11), %ymm6     # jp1

    # sum = km1 + kp1 + im1 + ip1 + jm1 + jp1
    vaddpd  %ymm2, %ymm0, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7

    # sum *= 0.125
    vmulpd  %ymm14, %ymm7, %ymm7
    # center *= 0.25
    vmulpd  %ymm15, %ymm1, %ymm1
    # result = center + sum
    vaddpd  %ymm7, %ymm1, %ymm1

    # Store result to destination
    vmovupd %ymm1, (%r15, %r10)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rax

    # k += 4
    addq    $4, %rdx

    cmpq    %rbp, %rdx
    jle     .vector_loop

    # ------------------- scalar cleanup k-loop -------------------
.scalar_loop:
    pushq   %rcx                    # save j*n_end
    movq    %r12, %rcx
    subq    $2, %rcx                # RCX = n-2 (scalar limit)

.scalar_loop_body:
    cmpq    %rcx, %rdx
    jg      .scalar_done            # k > n-2 -> exit scalar loop

    # Scalar loads
    movsd   -8(%r14, %r10), %xmm0   # center[k-1]
    movsd   (%r14, %r10), %xmm1     # center[k]
    movsd   8(%r14, %r10), %xmm2    # center[k+1]
    movsd   (%r14, %r8), %xmm3      # im1
    movsd   (%r14, %rax), %xmm4     # ip1
    movsd   (%r14, %r9), %xmm5      # jm1
    movsd   (%r14, %r11), %xmm6     # jp1

    # sum = km1 + kp1 + im1 + ip1 + jm1 + jp1
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0
    # sum *= 0.125
    mulsd   %xmm14, %xmm0
    # center *= 0.25
    mulsd   %xmm15, %xmm1
    # result = center + sum
    addsd   %xmm0, %xmm1

    # Store
    movsd   %xmm1, (%r15, %r10)

    # Advance pointers by 8 bytes (1 double)
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rax

    incq    %rdx
    jmp     .scalar_loop_body

.scalar_done:
    popq    %rcx                    # restore j*n_end

    # Next j
    addq    %r12, %rsi              # j*n += n
    jmp     .j_loop

.i_next:
    # Next i
    addq    %r13, %rdi              # Row_i += n^2
    jmp     .i_loop

.pass_done:
    # Swap source and destination for next pass
    xchgq   %r14, %r15

    # Decrement pass counter
    decq    %rbx
    jnz     .pass_loop

    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d

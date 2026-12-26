.section .rodata
.align 32
const_two:        .double 2.0
const_one_eighth: .double 0.125

.section .text
.globl heat3d
heat3d:
    # Prologue: save callee-saved registers and set up frame
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp            # space for locals: n_minus_5, n_minus_2

    # Arguments: RDI=tsteps, RSI=n, RDX=A, RCX=B
    mov     %rdi, %rbp           # tsteps counter (callee-saved)
    mov     %rsi, %r13           # n
    mov     %rdx, %r8            # src (A)
    mov     %rcx, %r9            # dst (B)

    # Compute strides
    mov     %r13, %rax
    imul    $8, %rax
    mov     %rax, %r10           # row_stride = n*8
    imul    %r13, %rax
    mov     %rax, %r11           # plane_stride = n*n*8

    # Compute n_minus_5 and n_minus_2, store in locals
    mov     %r13, %rax
    sub     $5, %rax
    mov     %rax, -16(%rbp)      # n_minus_5
    mov     %r13, %rax
    sub     $2, %rax
    mov     %rax, -8(%rbp)       # n_minus_2

    # Load constants into YMM registers
    vmovsd  const_two(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm12   # ymm12 = 2.0
    vmovsd  const_one_eighth(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm13   # ymm13 = 0.125

    # Main loop over tsteps
tsteps_loop:
    # Phase 1: src=%r8, dst=%r9
    call    do_phase
    xchg    %r8, %r9             # swap src and dst

    # Phase 2: src=%r8, dst=%r9
    call    do_phase
    xchg    %r8, %r9             # swap back

    dec     %rbp
    jnz     tsteps_loop

    # Epilogue
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# -----------------------------------------------------------------------------
# do_phase: performs one phase of the heat equation update.
#   Inputs (in registers, preserved across call):
#     %r8 = src pointer
#     %r9 = dst pointer
#     %r10 = row_stride
#     %r11 = plane_stride
#     %r13 = n
#     %rbp = heat3d's frame pointer (for accessing n_minus_5, n_minus_2)
#   Clobbers: caller-saved registers, ymm0-ymm13
# -----------------------------------------------------------------------------
do_phase:
    # Prologue: save callee-saved registers we modify
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Load constants
    vmovsd  const_two(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm12
    vmovsd  const_one_eighth(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm13

    # Load n_minus_2 into %r12 (loop limit for i and j)
    mov     -8(%rbp), %r12

    # i loop: 1 <= i <= n-2
    mov     $1, %r14
i_loop:
    cmp     %r12, %r14
    jg      i_loop_end

    # j loop: 1 <= j <= n-2
    mov     $1, %r15
j_loop:
    cmp     %r12, %r15
    jg      j_loop_end

    # ------------------------------------------------------------
    # Compute base pointers for this (i,j)
    #   %rbx = ptr_j       (src + i*plane_stride + j*row_stride)
    #   %rcx = ptr_jm1     (ptr_j - row_stride)
    #   %rdx = ptr_jp1     (ptr_j + row_stride)
    #   %rax = ptr_im1_j   (ptr_j - plane_stride)
    #   %rdi = ptr_ip1_j   (ptr_j + plane_stride)
    #   %rsi = dst_row_base (dst + i*plane_stride + j*row_stride)
    # ------------------------------------------------------------
    # dst_row_base
    mov     %r14, %rsi
    imul    %r11, %rsi
    add     %r9, %rsi
    mov     %r15, %rax
    imul    %r10, %rax
    add     %rax, %rsi

    # ptr_j
    mov     %r14, %rbx
    imul    %r11, %rbx
    add     %r8, %rbx
    mov     %r15, %rax
    imul    %r10, %rax
    add     %rax, %rbx

    # ptr_jm1
    mov     %rbx, %rcx
    sub     %r10, %rcx
    # ptr_jp1
    mov     %rbx, %rdx
    add     %r10, %rdx
    # ptr_im1_j
    mov     %rbx, %rax
    sub     %r11, %rax
    # ptr_ip1_j
    mov     %rbx, %rdi
    add     %r11, %rdi

    # Save j (%r15) on stack, use %r15 for k
    push    %r15
    mov     $1, %r15                # k = 1

    # ------------------------------------------------------------
    # Vector loop: process 4 doubles at a time while k <= n_minus_5
    # ------------------------------------------------------------
vector_loop:
    mov     -16(%rbp), %rax         # n_minus_5
    cmp     %rax, %r15
    jg      vector_done

    # Load 4 doubles from each needed location
    vmovupd (%rbx,%r15,8), %ymm0          # center (i,j,k)
    vmovupd -8(%rbx,%r15,8), %ymm5        # left_k (i,j,k-1)
    vmovupd 8(%rbx,%r15,8), %ymm6         # right_k (i,j,k+1)
    vmovupd (%rcx,%r15,8), %ymm3          # j-1
    vmovupd (%rdx,%r15,8), %ymm4          # j+1
    vmovupd (%rax,%r15,8), %ymm7          # i-1
    vmovupd (%rdi,%r15,8), %ymm8          # i+1

    # sum_neighbors = j-1 + j+1 + i-1 + i+1 + left_k + right_k
    vmovapd %ymm3, %ymm9
    vaddpd  %ymm4, %ymm9, %ymm9
    vaddpd  %ymm7, %ymm9, %ymm9
    vaddpd  %ymm8, %ymm9, %ymm9
    vaddpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm6, %ymm9, %ymm9

    # tmp = center * 2.0
    vmulpd  %ymm12, %ymm0, %ymm10
    # sum_neighbors += tmp
    vaddpd  %ymm10, %ymm9, %ymm9
    # result = sum_neighbors * 0.125
    vmulpd  %ymm13, %ymm9, %ymm9

    # Store result to destination
    vmovupd %ymm9, (%rsi,%r15,8)

    add     $4, %r15
    jmp     vector_loop

vector_done:
    # Restore j
    pop     %r15

    # ------------------------------------------------------------
    # Scalar remainder loop: process k from current %r15 to n-2
    # ------------------------------------------------------------
scalar_loop:
    cmp     %r12, %r15          # n_minus_2 in %r12
    jg      scalar_done

    # Compute ptr_im1_j = ptr_j - plane_stride
    mov     %rbx, %rax
    sub     %r11, %rax

    # Load scalar doubles
    vmovsd  (%rbx,%r15,8), %xmm0    # center
    vmovsd  -8(%rbx,%r15,8), %xmm5  # left_k
    vmovsd  8(%rbx,%r15,8), %xmm6   # right_k
    vmovsd  (%rcx,%r15,8), %xmm3    # j-1
    vmovsd  (%rdx,%r15,8), %xmm4    # j+1
    vmovsd  (%rax,%r15,8), %xmm7    # i-1
    vmovsd  (%rdi,%r15,8), %xmm8    # i+1

    # sum = j-1 + j+1 + i-1 + i+1 + left_k + right_k
    vaddsd  %xmm4, %xmm3, %xmm9
    vaddsd  %xmm7, %xmm9, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9
    vaddsd  %xmm5, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm9, %xmm9

    # tmp = center * 2.0
    vmulsd  %xmm12, %xmm0, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    # result = sum * 0.125
    vmulsd  %xmm13, %xmm9, %xmm9

    # Store
    vmovsd  %xmm9, (%rsi,%r15,8)

    inc     %r15
    jmp     scalar_loop

scalar_done:
    inc     %r15
    jmp     j_loop

j_loop_end:
    inc     %r14
    jmp     i_loop

i_loop_end:
    # Epilogue: restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

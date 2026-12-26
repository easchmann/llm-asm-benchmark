.code64
.section .text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Prologue: save callee-saved registers
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    # Arguments:
    # RDI = tsteps
    # RSI = n
    # RDX = A
    # RCX = B

    # Save A and B in callee-saved registers
    mov     r14, rdx          # r14 = A
    mov     r15, rcx          # r15 = B

    # Compute vec_count = (n-2)/4, rem = (n-2)%4
    mov     rax, rsi
    sub     rax, 2
    xor     rdx, rdx
    mov     rcx, 4
    div     rcx
    mov     r12, rax          # vec_count
    mov     r13, rdx          # rem

    # stride = n * 8 (bytes per row)
    lea     r8, [rsi*8]

    # Broadcast 0.2 to YMM5
    vbroadcastsd ymm5, [rip + CONST_0_2]

    # Outer loop over tsteps
    test    rdi, rdi
    jz      cleanup
outer_loop:
    # ----- Pass 1: B from A -----
    # src = A (r14), dst = B (r15)
    mov     r9, r14
    mov     r10, r15
    call    do_pass

    # ----- Pass 2: A from B -----
    # src = B (r15), dst = A (r14)
    mov     r9, r15
    mov     r10, r14
    call    do_pass

    dec     rdi
    jnz     outer_loop

cleanup:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

# do_pass: inlined subroutine for one Jacobi pass
# Inputs:
#   R9  = src base pointer
#   R10 = dst base pointer
#   R8  = stride (n*8)
#   RSI = n
#   R12 = vec_count
#   R13 = rem
#   YMM5 = 0.2
# Clobbers: RAX, RCX, RDX, R11, RBX, R9, R10
do_pass:
    # Initialize row base pointers for i=1
    mov     r11, r9                 # row_up_base = src
    lea     rax, [r9 + r8]          # row_curr_base = src + stride
    lea     rcx, [r9 + 2*r8]        # row_down_base = src + 2*stride
    lea     rdx, [r10 + r8]         # dst_row_base = dst + stride

    # Compute limit_curr = src + (n-1)*stride
    mov     rbx, rsi
    dec     rbx
    imul    rbx, r8
    add     rbx, r9                 # rbx = limit_curr

row_loop:
    # Column offset starts at 8 bytes (j=1)
    mov     r10, 8

    # Vector loop (4 doubles per iteration)
    mov     r9, r12                 # vector counter
    test    r9, r9
    jz      scalar_loop

vector_loop:
    vmovupd ymm0, [rax + r10]       # center
    vmovupd ymm1, [rax + r10 - 8]   # left
    vmovupd ymm2, [rax + r10 + 8]   # right
    vmovupd ymm3, [r11 + r10]       # up
    vmovupd ymm4, [rcx + r10]       # down

    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, ymm3
    vaddpd  ymm0, ymm0, ymm4
    vmulpd  ymm0, ymm0, ymm5        # *0.2
    vmovupd [rdx + r10], ymm0       # store

    add     r10, 32                 # advance offset by 4*8
    dec     r9
    jnz     vector_loop

    # Scalar loop for remainder columns (1..3)
scalar_loop:
    mov     r9, r13                 # scalar counter
    test    r9, r9
    jz      end_row

scalar_iter:
    vmovsd  xmm0, [rax + r10]       # center
    vmovsd  xmm1, [rax + r10 - 8]   # left
    vmovsd  xmm2, [rax + r10 + 8]   # right
    vmovsd  xmm3, [r11 + r10]       # up
    vmovsd  xmm4, [rcx + r10]       # down

    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vaddsd  xmm0, xmm0, xmm3
    vaddsd  xmm0, xmm0, xmm4
    vmulsd  xmm0, xmm0, xmm5        # *0.2 (low 64 bits of YMM5)
    vmovsd  [rdx + r10], xmm0

    add     r10, 8
    dec     r9
    jnz     scalar_iter

    # Advance to next row
end_row:
    add     r11, r8                 # row_up_base += stride
    add     rax, r8                 # row_curr_base += stride
    add     rcx, r8                 # row_down_base += stride
    add     rdx, r8                 # dst_row_base += stride
    cmp     rax, rbx                # reached limit_curr?
    jne     row_loop

    ret

.section .rodata
CONST_0_2:
    .double 0.2

.size jacobi2d, .-jacobi2d

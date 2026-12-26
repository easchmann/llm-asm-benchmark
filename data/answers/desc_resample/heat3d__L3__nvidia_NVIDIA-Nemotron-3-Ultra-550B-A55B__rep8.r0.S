.section .rodata
c_6_0:
    .double 6.0
c_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers and allocate stack space
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48                 # space for plane_stride, tsteps, plane_i_plus1_base, dst_plane_i_base, current_src, current_dst

    # Save arguments and compute constants
    mov [rsp+8], rdi            # tsteps
    mov rax, rsi
    imul rax, rsi               # rax = n*n
    mov [rsp], rax              # plane_stride
    mov [rsp+32], rdx           # current_src = A
    mov [rsp+40], rcx           # current_dst = B

    # Load vector constants
    vbroadcastsd ymm12, [rel c_6_0]      # 6.0
    vbroadcastsd ymm13, [rel c_0_125]    # 0.125

    # n in r13 (callee-saved)
    mov r13, rsi

    # Outer loop over tsteps
.tstep_loop:
    mov rax, [rsp+8]            # load tsteps
    test rax, rax
    jz .done
    dec rax
    mov [rsp+8], rax            # store decremented tsteps

    # Two passes per tstep: pass counter in rbx
    mov rbx, 2
.pass_loop:
    # Load current source and destination
    mov rdi, [rsp+32]           # src
    mov rsi, [rsp+40]           # dst

    # Initialize plane bases for i=1
    # plane_i_minus1_base = src + 1
    lea r14, [rdi + 1]
    # plane_i_base = src + plane_stride + 1
    mov rax, [rsp]              # plane_stride
    lea r15, [rdi + rax + 1]
    # plane_i_plus1_base = src + 2*plane_stride + 1
    lea rax, [rdi + 2*rax + 1]
    mov [rsp+16], rax
    # dst_plane_i_base = dst + plane_stride + 1
    mov rax, [rsp]              # plane_stride
    lea rax, [rsi + rax + 1]
    mov [rsp+24], rax

    # i counter in rbp, start at 1
    mov rbp, 1

.i_loop:
    # Load plane_i_plus1_base and dst_plane_i_base into temporaries
    mov r8, [rsp+16]
    mov r9, [rsp+24]

    # Initialize row bases for j=1
    # row_center_base = plane_i_base + n
    lea r10, [r15 + r13]
    # row_j_minus1_base = plane_i_base
    mov r11, r15
    # row_j_plus1_base = plane_i_base + 2*n
    lea rax, [r15 + 2*r13]
    # row_i_minus1_base = plane_i_minus1_base + n
    lea rcx, [r14 + r13]
    # row_i_plus1_base = plane_i_plus1_base + n
    lea rdx, [r8 + r13]
    # dst_row_base = dst_plane_i_base + n
    lea rsi, [r9 + r13]

    # j counter in r12, start at 1
    mov r12, 1

.j_loop:
    # Vectorized k loop
    # vec_count = (n-2) / 4
    mov r8, r13
    sub r8, 2
    shr r8, 2
    test r8, r8
    jz .scalar_loop

    # k_offset in r9, starts at 0
    xor r9, r9

.vec_loop:
    # Load 7 vectors
    vmovupd ymm1, [r10 + r9 - 8]    # center k-1
    vmovupd ymm0, [r10 + r9]        # center
    vmovupd ymm2, [r10 + r9 + 8]    # center k+1
    vmovupd ymm3, [rcx + r9]        # i-1
    vmovupd ymm4, [rdx + r9]        # i+1
    vmovupd ymm5, [r11 + r9]        # j-1
    vmovupd ymm6, [rax + r9]        # j+1

    # Sum of six neighbors
    vaddpd ymm7, ymm3, ymm4
    vaddpd ymm7, ymm7, ymm5
    vaddpd ymm7, ymm7, ymm6
    vaddpd ymm7, ymm7, ymm1
    vaddpd ymm7, ymm7, ymm2

    # center * 6.0
    vmovapd ymm8, ymm0
    vmulpd ymm0, ymm0, ymm12        # ymm12 = 6.0

    # sum - 6*center
    vsubpd ymm7, ymm7, ymm0

    # * 0.125
    vmulpd ymm7, ymm7, ymm13        # ymm13 = 0.125

    # new = center + update
    vaddpd ymm7, ymm7, ymm8

    # Store
    vmovupd [rsi + r9], ymm7

    add r9, 32
    dec r8
    jnz .vec_loop

.scalar_loop:
    # remainder = (n-2) & 3
    mov r8, r13
    sub r8, 2
    and r8, 3
    test r8, r8
    jz .j_loop_end

    # r9 already holds the byte offset for the first scalar element
.scalar_iter:
    vmovsd xmm0, [r10 + r9]                 # center
    vmovsd xmm1, [rcx + r9]                 # i-1
    vaddsd xmm1, xmm1, [rdx + r9]           # + i+1
    vaddsd xmm1, xmm1, [r11 + r9]           # + j-1
    vaddsd xmm1, xmm1, [rax + r9]           # + j+1
    vaddsd xmm1, xmm1, [r10 + r9 - 8]       # + k-1
    vaddsd xmm1, xmm1, [r10 + r9 + 8]       # + k+1

    vmovsd xmm2, xmm0
    vmulsd xmm2, xmm2, [rel c_6_0]          # 6*center
    vsubsd xmm1, xmm1, xmm2
    vmulsd xmm1, xmm1, [rel c_0_125]
    vaddsd xmm1, xmm1, xmm0
    vmovsd [rsi + r9], xmm1

    add r9, 8
    dec r8
    jnz .scalar_iter

.j_loop_end:
    # Update row bases for next j: add n
    add r10, r13
    add r11, r13
    add rax, r13
    add rcx, r13
    add rdx, r13
    add rsi, r13

    # Increment j counter
    inc r12
    # Check j <= n-2
    lea r8, [r13 - 2]
    cmp r12, r8
    jle .j_loop

    # End of j loop, update plane bases for next i
    mov rax, [rsp]              # plane_stride
    add r14, rax                # plane_i_minus1_base
    add r15, rax                # plane_i_base
    add qword [rsp+16], rax     # plane_i_plus1_base
    add qword [rsp+24], rax     # dst_plane_i_base

    # Increment i counter
    inc rbp
    # Check i <= n-2
    lea rax, [r13 - 2]
    cmp rbp, rax
    jle .i_loop

    # End of i loop, swap current_src and current_dst for next pass
    mov rax, [rsp+32]
    mov rdx, [rsp+40]
    mov [rsp+32], rdx
    mov [rsp+40], rax

    dec rbx
    jnz .pass_loop

    jmp .tstep_loop

.done:
    # Epilogue
    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.size heat3d, .-heat3d

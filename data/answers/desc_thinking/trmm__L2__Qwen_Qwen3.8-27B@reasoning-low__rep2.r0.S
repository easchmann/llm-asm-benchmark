.text
.globl trmm
.type trmm, @function

trmm:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 256

    ; Save callee-saved YMM registers (ymm0-ymm7)
    vmovups [rsp+0],   ymm0
    vmovups [rsp+32],  ymm1
    vmovups [rsp+64],  ymm2
    vmovups [rsp+96],  ymm3
    vmovups [rsp+128], ymm4
    vmovups [rsp+160], ymm5
    vmovups [rsp+192], ymm6
    vmovups [rsp+224], ymm7

    ; Load arguments (System V ABI: m=rdi, n=rsi, alpha=xmm0, A=rdx, B=rcx)
    mov r12, rdi              ; r12 = m
    mov r13, rsi              ; r13 = n
    mov r14, rdx              ; r14 = A
    mov r15, rcx              ; r15 = B
    vbroadcastsd ymm0, xmm0   ; ymm0 = alpha broadcast to 4 lanes

    ; Compute row strides in bytes
    mov r10, r12
    imul r10, r10, 8          ; r10 = m * 8 (A row stride)
    mov r11, r13
    imul r11, r11, 8          ; r11 = n * 8 (B row stride)

    ; ============================================================
    ; Main loop: for i = 0 to m-1
    ;   B(i,:) = alpha * ( B(i,:) + sum_{k=i+1}^{m-1} A(k,i)*B(k,:) )
    ; ============================================================
    xor ebx, ebx              ; rbx = i = 0

.Li_loop:
    cmp rbx, r12
    jge .Ldone

    ; r9 = &B(i, 0) = B + i * (n*8)
    mov rax, rbx
    imul rax, r11
    lea r9, [r15 + rax]

    ; r8 = column-i base in A: A + i*8
    ; (A(k,i) is at A + k*(m*8) + i*8 = r8 + k*r10)
    mov rax, rbx
    sal  rax, 3
    lea r8, [r14 + rax]

    ; --- Column loop: process 4 doubles at a time with YMM ---
    mov rcx, 0                ; rcx = byte offset within row
    mov rdx, r13              ; rdx = columns remaining

.Lj_loop:
    cmp rdx, 4
    jl  .Lj_tail

    ; ymm2 = B(i, j..j+3)  [accumulator starts with diagonal term: 1 * B(i,:)]
    vmovupd ymm2, [r9 + rcx]

    ; Set up k-loop pointers for k = i+1
    ;   rsi = &B(i+1, j) = B + (i+1)*(n*8) + rcx
    ;   rdi = &A(i+1, i) = r8 + (i+1)*(m*8)
    lea  rax, [rbx + 1]
    imul rax, r11
    lea  rsi, [r15 + rax + rcx]

    lea  rax, [rbx + 1]
    imul rax, r10
    lea  rdi, [r8 + rax]

    lea  rax, [rbx + 1]       ; rax = k = i+1

.Lk_loop:
    cmp rax, r12
    jge .Lk_done

    vmovupd   ymm1, [rsi]     ; ymm1 = B(k, j..j+3)
    vmovsd    xmm3, [rdi]     ; xmm3 = A(k, i)
    vbroadcastsd ymm3, xmm3   ; ymm3 = A(k,i) in all lanes
    vmulpd    ymm1, ymm1, ymm3
    vaddpd    ymm2, ymm2, ymm1

    add rsi, r11
    add rdi, r10
    inc rax
    jmp .Lk_loop

.Lk_done:
    vmulpd    ymm2, ymm2, ymm0   ; multiply by alpha
    vmovupd   [r9 + rcx], ymm2   ; store result

    add rcx, 32
    sub rdx, 4
    jmp .Lj_loop

    ; --- Tail: handle remaining 1-3 columns scalar ---
.Lj_tail:
    jz  .Lj_tail_done

.Ltail_col:
    vmovsd xmm4, [r9 + rcx]    ; accumulator = B(i, col)

    ; k-loop (scalar)
    lea  rax, [rbx + 1]
    imul rax, r11
    lea  rsi, [r15 + rax + rcx]

    lea  rax, [rbx + 1]
    imul rax, r10
    lea  rdi, [r8 + rax]

    lea  rax, [rbx + 1]

.Ltail_k:
    cmp rax, r12
    jge .Ltail_k_done

    vmovsd  xmm5, [rsi]
    vmovsd  xmm6, [rdi]
    vmulpd  xmm5, xmm5, xmm6
    vaddpd  xmm4, xmm4, xmm5

    add rsi, r11
    add rdi, r10
    inc rax
    jmp .Ltail_k

.Ltail_k_done:
    vmulpd  xmm4, xmm4, xmm0   ; *= alpha
    vmovsd  [r9 + rcx], xmm4

    add rcx, 8
    dec rdx
    jnz .Ltail_col

.Lj_tail_done:
    inc rbx
    jmp .Li_loop

    ; ============================================================
    ; Epilogue
    ; ============================================================
.Ldone:
    ; Restore callee-saved YMM registers
    vmovups ymm0,   [rsp+0]
    vmovups ymm1,   [rsp+32]
    vmovups ymm2,   [rsp+64]
    vmovups ymm3,   [rsp+96]
    vmovups ymm4,   [rsp+128]
    vmovups ymm5,   [rsp+160]
    vmovups ymm6,   [rsp+192]
    vmovups ymm7,   [rsp+224]

    add rsp, 256
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size trmm, .-trmm
